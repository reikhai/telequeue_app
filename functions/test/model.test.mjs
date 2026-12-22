// Waiting-time model and scoring. No emulators needed: npm run test:unit
import assert from 'node:assert/strict';
import { test } from 'node:test';

import evaluation from '../lib/evaluationMetrics.js';
import prediction from '../lib/prediction.js';

const { matchActualWaits, metrics, takeSnapshots } = evaluation;
const { estimateWaitingList, updateEmaOnCompletedCall } = prediction;

const model = { baselineMeanMin: 10, emaMeanMin: 10, alpha: 0.3 };
const waits = (ids, m, elapsed, field) =>
  [...estimateWaitingList(ids, m, elapsed).values()].map((e) => e[field]);

test('ETA-01 idle doctor: 0, 10 and 20 minutes from both methods', () => {
  assert.deepEqual(waits(['A', 'B', 'C'], model, null, 'etaFixedMinutes'), [0, 10, 20]);
  assert.deepEqual(waits(['A', 'B', 'C'], model, null, 'etaEmaMinutes'), [0, 10, 20]);
  assert.deepEqual(waits(['A', 'B', 'C'], model, null, 'position'), [1, 2, 3]);
});

test('ETA-02 4 minutes into a call: the first patient waits 6, by each method\'s own mean', () => {
  assert.deepEqual(waits(['A', 'B'], model, 4, 'etaFixedMinutes'), [6, 16]);
  const adapted = { ...model, emaMeanMin: 13 };
  assert.deepEqual(waits(['A', 'B'], adapted, 4, 'etaFixedMinutes'), [6, 16]);
  assert.deepEqual(waits(['A', 'B'], adapted, 4, 'etaEmaMinutes'), [9, 22]);
});

test('ETA-03 a 20-minute call moves the EMA from 10 to 13; the baseline stays', () => {
  const updated = updateEmaOnCompletedCall(model, 20);
  assert.deepEqual(updated, { baselineMeanMin: 10, emaMeanMin: 13, alpha: 0.3 });
  assert.equal(model.emaMeanMin, 10); // the input is not modified
  assert.deepEqual(waits(['A', 'B', 'C'], updated, null, 'etaEmaMinutes'), [0, 13, 26]);
  assert.deepEqual(waits(['A', 'B', 'C'], updated, null, 'etaFixedMinutes'), [0, 10, 20]);
});

test('ETA-12 a call longer than the mean leaves zero remaining, never negative', () => {
  assert.deepEqual(waits(['A', 'B'], model, 25, 'etaFixedMinutes'), [0, 10]);
});

test('ETA-13 forecast 8, actual 10: error -2, MAE 2, MBE -2', () => {
  assert.deepEqual(metrics([{ predictedMin: 8, actualMin: 10 }]), { n: 1, mae: 2, mbe: -2 });
  // Opposite errors cancel in MBE but not in MAE.
  assert.deepEqual(
    metrics([{ predictedMin: 8, actualMin: 10 }, { predictedMin: 14, actualMin: 10 }]),
    { n: 2, mae: 3, mbe: 1 },
  );
});

// A made-up log to check the scoring. These are not experiment results.
const events = [
  [1, 'JOIN', 'A', 0], [2, 'JOIN', 'B', 0], [3, 'JOIN', 'C', 0],
  [4, 'CALL_START', 'A', 1], [5, 'CANCEL', 'B', 5],
  [6, 'CALL_END', 'A', 21], [7, 'CALL_START', 'C', 22],
].map(([eventSequence, eventType, entryId, simTimeMin]) => ({ eventSequence, eventType, entryId, simTimeMin }));
const checkpoint = (eventSequence, simTimeMin, waitingOrder, activeElapsedMinutes) => ({
  scenarioId: 'unit', seed: 1, eventSequence, simTimeMin, waitingOrder, activeElapsedMinutes, modelVersion: 'fixed-v1-ema-v1',
});

test('ETA-14 a patient who cancels before a call is not scored', () => {
  const saved = takeSnapshots(checkpoint(3, 0, ['A', 'B', 'C'], null), model);
  const { fixed, ema, excluded } = matchActualWaits(saved, events);
  assert.equal(excluded, 1);
  assert.deepEqual(fixed, [{ predictedMin: 0, actualMin: 1 }, { predictedMin: 20, actualMin: 22 }]);
  assert.equal(ema.length, fixed.length);
});

test('ETA-15 both methods share order and checkpoints but predict separately', () => {
  const before = takeSnapshots(checkpoint(3, 0, ['A', 'B', 'C'], null), model);
  const copy = structuredClone(before);
  const adapted = updateEmaOnCompletedCall(model, 20);
  const after = takeSnapshots(checkpoint(6, 21, ['C', 'D'], null), adapted);
  assert.deepEqual(before, copy); // earlier forecasts are not rewritten
  assert.deepEqual(after.map((s) => [s.entryId, s.patientsAhead, s.etaFixedMinutes, s.etaEmaMinutes]), [
    ['C', 0, 0, 0], ['D', 1, 10, 13],
  ]);
  const { fixed, ema } = matchActualWaits([...before, ...after], events);
  assert.deepEqual(fixed.map((p) => p.actualMin), ema.map((p) => p.actualMin));
  // A call that started before the checkpoint is never used as its outcome.
  const late = takeSnapshots(checkpoint(6, 21, ['A'], null), model);
  assert.equal(matchActualWaits(late, events).excluded, 1);
});

test('invalid input is rejected', () => {
  for (const alpha of [0, -0.1, 1.1, NaN]) {
    assert.throws(() => estimateWaitingList(['A'], { ...model, alpha }, null));
  }
  for (const bad of [-1, NaN, Infinity]) {
    assert.throws(() => updateEmaOnCompletedCall(model, bad));
    assert.throws(() => estimateWaitingList(['A'], model, bad));
    assert.throws(() => estimateWaitingList(['A'], { ...model, emaMeanMin: bad }, null));
  }
  assert.throws(() => estimateWaitingList(['A', 'A'], model, null));
  assert.throws(() => metrics([]));
  assert.throws(() => metrics([{ predictedMin: NaN, actualMin: 1 }]));
});
