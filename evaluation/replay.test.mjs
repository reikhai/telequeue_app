import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { generateSplit, toText } from './generate.mjs';
import { assertParity } from './parity.mjs';
import { predict, replay, summarize, updateEma } from './replay.mjs';

const e = (eventSequence, timeMin, type, entryId) =>
  ({eventSequence, timeMin, type, entryId});
const f = (events) => ({
  scenarioId: 'TEST', split: 'tuning', seed: 1,
  initialMeanMin: 10, alpha: 0.3, events,
});

test('EMA updates on completed duration only', () => {
  assert.equal(updateEma(10, 20, 0.3), 13);
});

test('MAE and MBE sign convention', () => {
  const m = summarize([{predicted: 7, actual: 10}, {predicted: 16, actual: 10}]);
  assert.equal(m.MAE, 4.5);
  assert.equal(m.MBE, 1.5);
});

test('PENDING does not reorder; APPROVED does', () => {
  const r = replay(f([
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'),
    e(3, 2, 'PRIORITY_REQUEST', 'B'),
    e(4, 3, 'PRIORITY_APPROVE', 'B'),
    e(5, 4, 'CALL_START', 'B'), e(6, 10, 'CALL_END', 'B'),
    e(7, 11, 'CALL_START', 'A'), e(8, 20, 'CALL_END', 'A'),
  ]));
  const pos = (seq, id) => r.snapshots.find(s =>
    s.eventSequence === seq && s.entryId === id)?.queuePosition;
  assert.equal(pos(3, 'A'), 1);
  assert.equal(pos(3, 'B'), 2);
  assert.equal(pos(4, 'B'), 1);
  assert.equal(pos(4, 'A'), 2);
});

test('cannot start second active call or bypass first in order', () => {
  assert.throws(() => replay(f([
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'),
    e(3, 2, 'CALL_START', 'B'),
  ])), /next eligible/);
});

test('cancelled patient snapshots are excluded from scoring', () => {
  const r = replay(f([
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'),
    e(3, 2, 'CANCEL', 'B'),
    e(4, 3, 'CALL_START', 'A'), e(5, 9, 'CALL_END', 'A'),
  ]));
  assert(r.snapshots.some(s => s.entryId === 'B' &&
    s.scoringStatus === 'NOT_SCORED_CANCELLED'));
  assert(r.snapshots.filter(s => s.scoringStatus === 'SCORED')
    .every(s => s.entryId === 'A'));
});

test('no EMA update before CALL_END', () => {
  const r = replay(f([
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'),
    e(3, 2, 'CALL_START', 'A'),
    e(4, 3, 'PRIORITY_REQUEST', 'B'),
    e(5, 4, 'PRIORITY_REJECT', 'B'),
    e(6, 14, 'CALL_END', 'A'),
    e(7, 15, 'CALL_START', 'B'), e(8, 24, 'CALL_END', 'B'),
  ]));
  const before = r.snapshots.find(s => s.eventSequence === 5 && s.entryId === 'B');
  const after = r.snapshots.find(s => s.eventSequence === 6 && s.entryId === 'B');
  assert.equal(before.emaMeanMin, 10);
  assert.equal(after.emaMeanMin, 10.6);
});

// The tests above are from the guide. The rest were added for this project.

test('worked example: every forecast, wait and metric by hand', () => {
  const r = replay(f([
    e(1, 0, 'JOIN', 'A'), e(2, 0, 'JOIN', 'B'), e(3, 0, 'JOIN', 'C'),
    e(4, 1, 'CALL_START', 'A'), e(5, 21, 'CALL_END', 'A'), // 20 min: EMA 13
    e(6, 22, 'CALL_START', 'B'), e(7, 34, 'CALL_END', 'B'), // 12 min: EMA 12.7
    e(8, 35, 'CALL_START', 'C'),
  ]));
  const errors = field => r.snapshots.map(s => +(s[field] - s.actualWaitMin).toFixed(9));
  const same = [-1, -1, -12, -1, -12, -15, -11, -14, -1];
  assert.deepEqual(errors('predFixedMin'), [...same, -4, -3, -1]);
  assert.deepEqual(errors('predEmaMin'), [...same, -1, 0, -1]);
  assert.deepEqual([r.scoredCount, r.patientCount], [12, 3]);
  assert.ok(Math.abs(r.fixed.MAE - 76 / 12) < 1e-9 && Math.abs(r.fixed.MBE + 76 / 12) < 1e-9);
  assert.ok(Math.abs(r.ema.MAE - 70 / 12) < 1e-9 && Math.abs(r.deltaMAE + 6 / 12) < 1e-9);
});

test('a call in the same minute as the checkpoint is a wait of zero', () => {
  const r = replay(f([e(1, 5, 'JOIN', 'A'), e(2, 5, 'CALL_START', 'A')]));
  assert.deepEqual([r.snapshots[0].scoringStatus, r.snapshots[0].actualWaitMin], ['SCORED', 0]);
});

test('a session with no calls is not scoreable, rather than zero error', () => {
  const r = replay(f([e(1, 0, 'JOIN', 'A'), e(2, 1, 'CANCEL', 'A')]));
  assert.deepEqual([r.scoredCount, r.fixed, r.ema, r.deltaMAE], [0, null, null, null]);
});

test('forecasts do not depend on later events', () => {
  const events = [
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'), e(3, 2, 'JOIN', 'C'),
    e(4, 3, 'CALL_START', 'A'), e(5, 30, 'CALL_END', 'A'), e(6, 31, 'CANCEL', 'B'),
  ];
  const all = predict(f(events));
  for (let n = 1; n <= events.length; n++) {
    assert.deepEqual(predict(f(events.slice(0, n))), all.filter(s => s.eventSequence <= n));
  }
});

test('approval order, no interruption, and new arrivals stay behind', () => {
  const s = predict(f([
    e(1, 0, 'JOIN', 'A'), e(2, 1, 'JOIN', 'B'), e(3, 2, 'JOIN', 'C'), e(4, 3, 'JOIN', 'D'),
    e(5, 4, 'CALL_START', 'A'),
    e(6, 5, 'PRIORITY_REQUEST', 'C'), e(7, 5, 'PRIORITY_REQUEST', 'D'),
    e(8, 6, 'PRIORITY_APPROVE', 'D'), e(9, 6, 'PRIORITY_APPROVE', 'C'),
    e(10, 7, 'JOIN', 'E'), e(11, 8, 'CANCEL', 'D'),
  ]));
  const at = seq => s.filter(x => x.eventSequence === seq);
  assert.deepEqual(at(7).map(x => x.entryId), ['B', 'C', 'D']);
  assert.deepEqual(at(10).map(x => x.entryId), ['D', 'C', 'B', 'E']);
  assert.ok(at(10).every(x => x.activeEntryId === 'A'));
  assert.deepEqual(at(11).map(x => x.entryId), ['C', 'B', 'E']);
});

test('impossible events are rejected', () => {
  const a = e(1, 0, 'JOIN', 'A');
  const bad = [
    [a, e(2, 1, 'JOIN', 'A')],
    [a, e(1, 1, 'CANCEL', 'A')],
    [a, e(2, 1, 'CALL_END', 'A')],
    [a, e(2, 1, 'PRIORITY_APPROVE', 'A')],
    [a, e(2, 1, 'CALL_START', 'A'), e(3, 2, 'CANCEL', 'A')],
    [a, e(2, 1, 'CALL_START', 'A'), e(3, 2, 'CALL_END', 'A'), e(4, 3, 'CALL_END', 'A')],
    [a, e(2, 1, 'EMERGENCY', 'A')],
  ];
  for (const events of bad) assert.throws(() => replay(f(events)));
});

const tuning = generateSplit('tuning', { alpha: 0.3 });

test('the generator gives the same logs every time, and differs by split', () => {
  assert.deepEqual(generateSplit('tuning', { alpha: 0.3 }).map(([, x]) => toText(x)),
    tuning.map(([, x]) => toText(x)));
  assert.equal(new Set(tuning.map(([, x]) => JSON.stringify(x.events))).size, tuning.length);
  assert.ok(tuning.every(([, x]) => JSON.stringify(JSON.parse(toText(x))) === JSON.stringify(x)));
});

function checkCases(files) {
  const seen = {};
  for (const [name, { scenarioId, events }] of files) {
    const has = type => events.some(x => x.type === type);
    if (scenarioId !== 'S06') {
      assert.ok(!events.some(x => x.type.startsWith('PRIORITY')), name);
      assert.equal(has('CANCEL'), scenarioId === 'S04', name);
      continue;
    }
    const active = seq => {
      const last = events.filter(x => x.eventSequence < seq && x.type.startsWith('CALL_')).at(-1);
      return last?.type === 'CALL_START';
    };
    const approvals = events.filter(x => x.type === 'PRIORITY_APPROVE');
    const count = (key, yes) => { seen[key] = (seen[key] ?? 0) + Number(yes); };
    count('rejected', has('PRIORITY_REJECT'));
    count('several approved', approvals.length > 1);
    count('requested during a call', events.some(x => x.type === 'PRIORITY_REQUEST' && active(x.eventSequence)));
    count('approved during a call', approvals.some(x => active(x.eventSequence)));
    count('approved, then cancelled', events.some(x => x.type === 'CANCEL' && approvals.some(y => y.entryId === x.entryId)));
    count('joined after an approval', events.some(x => x.type === 'JOIN' && x.eventSequence > approvals[0].eventSequence));
  }
  for (const [key, sessions] of Object.entries(seen)) assert.ok(sessions >= 5, `${key}: ${sessions} sessions`);
}

test('S01-S05 have no priority events; S06 covers every required case', () => {
  checkCases(tuning);
});

const heldout = new URL('./fixtures/heldout/', import.meta.url);
const frozen = fs.existsSync(heldout) ? fs.readdirSync(heldout).filter(n => n.endsWith('.json')) : [];
test('the frozen held-out logs cover the same cases', { skip: frozen.length === 0 }, () => {
  checkCases(frozen.map(n => [n, JSON.parse(fs.readFileSync(new URL(n, heldout), 'utf8'))]));
});

test('parity: the replay matches the app model on every tuning forecast', () => {
  const compared = tuning.reduce((sum, [, x]) => sum + assertParity(x), 0);
  assert.ok(compared > 1000, `${compared}`);
});
