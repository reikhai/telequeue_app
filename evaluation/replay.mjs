// Offline replay of a synthetic event log, from the Step 06 guide (section 7).
// predict() makes the forecasts and score() compares them with what happened,
// so a forecast can never use a later event. parity.mjs checks these formulas
// against the app's own model in functions/src/prediction.ts.
import fs from 'node:fs';
import crypto from 'node:crypto';

const allowed = new Set([
  'JOIN', 'CANCEL', 'CALL_START', 'CALL_END',
  'PRIORITY_REQUEST', 'PRIORITY_APPROVE', 'PRIORITY_REJECT',
]);

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

export function updateEma(previous, durationMin, alpha) {
  assert(Number.isFinite(previous) && previous >= 0, 'invalid previous EMA');
  assert(Number.isFinite(durationMin) && durationMin >= 0, 'invalid duration');
  assert(Number.isFinite(alpha) && alpha > 0 && alpha <= 1, 'invalid alpha');
  return alpha * durationMin + (1 - alpha) * previous;
}

export function summarize(pairs) {
  assert(pairs.length > 0, 'cannot score an empty group');
  const errors = pairs.map(({ predicted, actual }) => {
    assert(Number.isFinite(predicted) && Number.isFinite(actual), 'invalid pair');
    return predicted - actual;
  });
  return {
    n: errors.length,
    MAE: errors.reduce((s, e) => s + Math.abs(e), 0) / errors.length,
    MBE: errors.reduce((s, e) => s + e, 0) / errors.length,
  };
}

/** First pass: forecasts after every event, for every waiting patient. */
export function predict(fixture) {
  const { scenarioId, split, seed, initialMeanMin: m0, alpha, events } = fixture;
  assert(typeof scenarioId === 'string' && scenarioId.length > 0, 'scenarioId required');
  assert(split === 'tuning' || split === 'heldout', 'split must be explicit');
  assert(Number.isFinite(m0) && m0 > 0, 'invalid initial mean');
  assert(Number.isFinite(alpha) && alpha > 0 && alpha <= 1, 'invalid alpha');
  assert(Array.isArray(events), 'events must be an array');

  const sorted = [...events].sort((a, b) =>
    a.timeMin - b.timeMin || a.eventSequence - b.eventSequence);
  const ids = new Set();
  const patients = new Map();
  const snapshots = [];
  let activeId = null;
  let activeStartedMin = null;
  let ema = m0;
  let approvalCounter = 0;
  let previousSequence = 0;
  let previousTime = -Infinity;

  function waitingOrder() {
    return [...patients.values()]
      .filter(p => p.state === 'WAITING')
      .sort((a, b) => {
        if (a.tier !== b.tier) return a.tier === 'APPROVED' ? -1 : 1;
        return a.tier === 'APPROVED'
          ? a.approvalSequence - b.approvalSequence || a.id.localeCompare(b.id)
          : a.arrivalSequence - b.arrivalSequence || a.id.localeCompare(b.id);
      });
  }

  for (const event of sorted) {
    const { type, entryId, timeMin: t, eventSequence: seq } = event;
    assert(allowed.has(type), `unknown event ${type}`);
    assert(Number.isFinite(t) && t >= 0, 'invalid time');
    assert(Number.isSafeInteger(seq) && seq > previousSequence, 'non-monotonic event sequence');
    assert(t >= previousTime, 'event timestamp moved backwards');
    previousSequence = seq;
    previousTime = t;
    assert(typeof entryId === 'string' && entryId.length > 0, 'entryId required');

    if (type === 'JOIN') {
      assert(!ids.has(entryId), 'duplicate entry ID');
      ids.add(entryId);
      patients.set(entryId, {
        id: entryId, arrivalSequence: seq, state: 'WAITING',
        tier: 'NORMAL', review: 'NONE', approvalSequence: null,
      });
    } else {
      const p = patients.get(entryId);
      assert(p, `unknown entry ${entryId}`);
      switch (type) {
        case 'PRIORITY_REQUEST':
          assert(p.state === 'WAITING' && p.review === 'NONE', 'invalid request');
          p.review = 'PENDING';
          break;
        case 'PRIORITY_APPROVE':
          assert(p.state === 'WAITING' && p.review === 'PENDING', 'invalid approval');
          p.review = 'APPROVED';
          p.tier = 'APPROVED';
          p.approvalSequence = ++approvalCounter;
          break;
        case 'PRIORITY_REJECT':
          assert(p.state === 'WAITING' && p.review === 'PENDING', 'invalid rejection');
          p.review = 'REJECTED';
          break;
        case 'CANCEL':
          assert(p.state === 'WAITING', 'only WAITING can cancel');
          p.state = 'CANCELLED';
          break;
        case 'CALL_START':
          assert(activeId === null, 'one doctor: active call already exists');
          assert(p.state === 'WAITING', 'CALL_START requires WAITING');
          assert(waitingOrder()[0]?.id === entryId, 'doctor must call next eligible');
          p.state = 'IN_CALL';
          activeId = entryId;
          activeStartedMin = t;
          break;
        case 'CALL_END':
          assert(activeId === entryId && p.state === 'IN_CALL', 'invalid CALL_END');
          ema = updateEma(ema, t - activeStartedMin, alpha);
          p.state = 'COMPLETED';
          activeId = null;
          activeStartedMin = null;
          break;
      }
    }

    const ordered = waitingOrder();
    const elapsed = activeId === null ? 0 : t - activeStartedMin;
    ordered.forEach((p, numberAhead) => {
      const residual = mean => activeId === null ? 0 : Math.max(0, mean - elapsed);
      snapshots.push({
        scenarioId, split, seed, eventSequence: seq, checkpointTimeMin: t,
        entryId: p.id, queueVersion: seq, queuePosition: numberAhead + 1,
        numberAhead, activeEntryId: activeId, elapsedActiveMin: elapsed,
        fixedMeanMin: m0, emaMeanMin: ema, alpha,
        predFixedMin: residual(m0) + numberAhead * m0,
        predEmaMin: residual(ema) + numberAhead * ema,
        actualCallStartMin: null, actualWaitMin: null,
        scoringStatus: 'PENDING_OUTCOME', modelVersion: 'fixed-v1-ema-v1',
      });
    });
  }

  return snapshots;
}

/** Second pass: pairs saved forecasts with the call starts seen later. */
export function score(snapshots, events) {
  const calls = new Map(events.filter(e => e.type === 'CALL_START').map(e => [e.entryId, e]));
  const cancelled = new Set(events.filter(e => e.type === 'CANCEL').map(e => e.entryId));
  return snapshots.map(s => {
    const call = calls.get(s.entryId);
    // Compared by sequence, not time: a call in the same minute as the
    // checkpoint is a real wait of zero, not a missing one.
    const valid = call !== undefined && call.eventSequence > s.eventSequence;
    return {
      ...s,
      actualCallStartMin: valid ? call.timeMin : null,
      actualWaitMin: valid ? call.timeMin - s.checkpointTimeMin : null,
      scoringStatus: valid ? 'SCORED' :
        cancelled.has(s.entryId) ? 'NOT_SCORED_CANCELLED' : 'NOT_SCORED_NO_CALL_START',
    };
  });
}

export function replay(fixture) {
  const { scenarioId, split, seed, events } = fixture;
  const evaluated = score(predict(fixture), events);
  const scored = evaluated.filter(s => s.scoringStatus === 'SCORED');
  if (scored.length === 0) {
    return { scenarioId, split, seed, snapshots: evaluated, scoredCount: 0,
      patientCount: 0, fixed: null, ema: null, deltaMAE: null };
  }
  const fixed = summarize(scored.map(s => ({predicted: s.predFixedMin, actual: s.actualWaitMin})));
  const emaResult = summarize(scored.map(s => ({predicted: s.predEmaMin, actual: s.actualWaitMin})));
  return {
    scenarioId, split, seed, snapshots: evaluated, scoredCount: scored.length,
    patientCount: new Set(scored.map(s => s.entryId)).size,
    fixed, ema: emaResult, deltaMAE: emaResult.MAE - fixed.MAE,
  };
}

export function checksum(text) {
  return crypto.createHash('sha256').update(text).digest('hex');
}

// CLI: node evaluation/replay.mjs evaluation/fixtures/heldout/S06.json
if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const filename = process.argv[2];
  assert(filename, 'usage: node replay.mjs <fixture.json>');
  const raw = fs.readFileSync(filename, 'utf8');
  const result = replay(JSON.parse(raw));
  fs.mkdirSync('evaluation/output', {recursive: true});
  fs.writeFileSync(`evaluation/output/${result.scenarioId}-snapshots.json`,
    JSON.stringify(result.snapshots, null, 2));
  console.log(JSON.stringify({
    scenarioId: result.scenarioId, split: result.split, seed: result.seed,
    sha256: checksum(raw), nCheckpoints: result.scoredCount,
    nPatients: result.patientCount, fixed: result.fixed,
    ema: result.ema, deltaMAE: result.deltaMAE,
  }, null, 2));
}
