// Proves the replay calculates exactly what the app does, by running the app's
// compiled model on the same inputs. Build it first: npm --prefix functions run build
import assert from 'node:assert/strict';

import app from '../functions/lib/prediction.js';
import appScoring from '../functions/lib/evaluationMetrics.js';
import { predict, score, summarize } from './replay.mjs';

const near = (actual, expected, what) =>
  assert.ok(Math.abs(actual - expected) < 1e-9, `${what}: ${actual} is not ${expected}`);

/** Throws at the first difference. Returns how many forecasts were compared. */
export function assertParity(fixture) {
  const snapshots = predict(fixture);
  let model = {
    baselineMeanMin: fixture.initialMeanMin,
    emaMeanMin: fixture.initialMeanMin,
    alpha: fixture.alpha,
  };
  let startedAt = null;
  const appSnapshots = [];
  for (const { eventSequence, timeMin, type } of fixture.events) {
    if (type === 'CALL_START') startedAt = timeMin;
    if (type === 'CALL_END') {
      model = app.updateEmaOnCompletedCall(model, timeMin - startedAt);
      startedAt = null;
    }
    const ours = snapshots.filter((s) => s.eventSequence === eventSequence);
    const theirs = appScoring.takeSnapshots({
      scenarioId: fixture.scenarioId, seed: fixture.seed, eventSequence, simTimeMin: timeMin,
      waitingOrder: ours.map((s) => s.entryId),
      activeElapsedMinutes: startedAt === null ? null : timeMin - startedAt,
      modelVersion: 'fixed-v1-ema-v1',
    }, model);
    assert.equal(theirs.length, ours.length);
    ours.forEach((s, i) => {
      assert.deepEqual([s.entryId, s.numberAhead], [theirs[i].entryId, theirs[i].patientsAhead]);
      near(s.predFixedMin, theirs[i].etaFixedMinutes, 'fixed estimate');
      near(s.predEmaMin, theirs[i].etaEmaMinutes, 'EMA estimate');
    });
    appSnapshots.push(...theirs);
  }

  const scored = score(snapshots, fixture.events).filter((s) => s.scoringStatus === 'SCORED');
  const matched = appScoring.matchActualWaits(appSnapshots, fixture.events.map((e) => ({
    eventSequence: e.eventSequence, eventType: e.type, entryId: e.entryId, simTimeMin: e.timeMin,
  })));
  for (const [field, rows] of [['predFixedMin', matched.fixed], ['predEmaMin', matched.ema]]) {
    const mine = summarize(scored.map((s) => ({ predicted: s[field], actual: s.actualWaitMin })));
    const app = appScoring.metrics(rows);
    assert.equal(mine.n, app.n);
    near(mine.MAE, app.mae, 'MAE');
    near(mine.MBE, app.mbe, 'MBE');
  }
  return snapshots.length;
}
