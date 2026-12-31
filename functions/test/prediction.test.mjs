// Waiting-time estimates in the live queue (Step 04). See queue.test.mjs for
// how to run them. model.test.mjs covers the formulas.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import {
  assertNear,
  assertQueue,
  call,
  DOCS,
  eventTypes,
  joinInOrder,
  list,
  patients,
  queueState,
  resetQueue,
  send,
  user,
  waiting,
} from './helpers.mjs';

beforeEach(resetQueue);

const model = async () => (await queueState()).prediction;
const emas = async () => (await waiting()).map((e) => e.etaEmaMinutes);

/** Moves the active call's start into the past, to stand in for a long call. */
async function backdateCall(minutes) {
  const { activeEntryId } = await queueState();
  const { status } = await send(
    'PATCH',
    `${DOCS}/consultations/${activeEntryId}?updateMask.fieldPaths=startAt`,
    {
      token: 'owner',
      body: { fields: { startAt: { timestampValue: new Date(Date.now() - minutes * 60_000).toISOString() } } },
    },
  );
  assert.equal(status, 200);
}

test('ETA-01/04 joins and cancellations recalculate waits but never the EMA', async () => {
  const [a, b, c] = await patients(3);
  const before = await model();
  await joinInOrder([a, b, c]);
  assert.deepEqual((await waiting()).map((e) => e.etaFixedMinutes), [0, 10, 20]);
  assert.deepEqual(await emas(), [0, 10, 20]);
  await call('cancelQueue', a);
  assert.deepEqual(await emas(), [0, 10]);
  await assertQueue([b, c]);
  const cancelled = (await list('queueEntries')).find((e) => e.patientId === a.uid);
  assert.deepEqual(
    [cancelled.position, cancelled.etaMinutes, cancelled.etaFixedMinutes, cancelled.etaEmaMinutes, cancelled.etaCalculatedAt],
    [null, null, null, null, null],
  );
  assert.deepEqual(await model(), before);
});

test('ETA-02 waits include the time left in the active call', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  await call('callNext', doctor);
  (await emas()).forEach((eta, i) => assertNear(eta, 10 + i * 10, 0.1));
  await backdateCall(4);
  await joinInOrder([d]); // any queue change refreshes everyone
  (await emas()).forEach((eta, i) => assertNear(eta, 6 + i * 10, 0.1));
  await assertQueue([b, c, d]);
});

test('ETA-03/09 completing a call updates the EMA exactly once', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c, d]);
  await call('callNext', doctor);
  await backdateCall(20);
  const results = await Promise.all([1, 2, 3].map(() => call('completeCall', doctor, { durationMinutes: 500 })));
  assert.equal(results.filter((r) => r.entryId).length, 1, JSON.stringify(results));
  assert.equal(results.filter((r) => r.error === 'FAILED_PRECONDITION').length, 2);
  assert.equal((await call('completeCall', doctor)).error, 'FAILED_PRECONDITION');

  const saved = await model();
  assertNear(saved.emaMeanMin, 11, 0.05);
  assert.deepEqual([saved.baselineMeanMin, saved.alpha, saved.completedCallCount], [10, 0.1, 1]);
  const ended = (await list('auditEvents')).filter((e) => e.eventType === 'CALL_END');
  assert.equal(ended.length, 1);
  assert.equal(saved.lastUpdatedEventSequence, ended[0].eventSequence);
  assert.equal(ended[0].metadata.emaMeanMin, saved.emaMeanMin);
  assert.deepEqual((await waiting()).map((e) => e.etaFixedMinutes), [0, 10, 20]);
  (await emas()).forEach((eta, i) => assertNear(eta, i * 11, 0.1));
  await assertQueue([b, c, d]);
});

test('ETA-05/08 pending and rejected requests change neither order, waits nor EMA', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const [before, waits] = [await model(), await emas()];
  const { requestId } = await call('requestPriority', b);
  assert.deepEqual(await emas(), waits);
  await assertQueue([a, b]);
  await call('reviewPriority', doctor, { requestId, decision: 'REJECTED' });
  assert.deepEqual(await emas(), waits);
  await assertQueue([a, b]);
  assert.deepEqual(await model(), before);
});

test('ETA-06/07 approval recalculates waits, with or without an active call', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c, d]);
  const before = await model();
  const approve = async (person) => {
    const { requestId } = await call('requestPriority', person);
    await call('reviewPriority', doctor, { requestId, decision: 'APPROVED' });
  };
  await approve(b);
  await assertQueue([b, a, c, d]);
  assert.deepEqual(await emas(), [0, 10, 20, 30]);
  const { entryId } = await call('callNext', doctor);
  await backdateCall(4);
  await approve(d);
  assert.equal((await queueState()).activeEntryId, entryId); // B's call goes on
  await assertQueue([d, a, c]);
  assertNear((await emas())[0], 6, 0.1);
  assert.deepEqual(await model(), before);
});

test('ETA-10 clients cannot write estimates or the model; patients cannot read it', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  const { entryId } = await call('joinQueue', a);
  const write = async (who, path, field) =>
    (await send('PATCH', `${DOCS}/${path}?updateMask.fieldPaths=${field}`, {
      token: who.token,
      body: { fields: { [field.split('.')[0]]: { doubleValue: 1 } } },
    })).status;
  for (const who of [a, doctor]) {
    for (const field of ['etaEmaMinutes', 'etaFixedMinutes', 'etaMinutes']) {
      assert.equal(await write(who, `queueEntries/${entryId}`, field), 403);
    }
    assert.equal(await write(who, 'systemState/mainDoctor', 'prediction'), 403);
  }
  assert.equal((await send('GET', `${DOCS}/systemState/mainDoctor`, { token: a.token })).status, 403);
});

test('ETA-11 completing, joining and approving at once stays consistent', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  const { requestId } = await call('requestPriority', c);
  await call('callNext', doctor);
  await backdateCall(20);
  const results = await Promise.all([
    call('completeCall', doctor),
    call('joinQueue', d),
    call('reviewPriority', doctor, { requestId, decision: 'APPROVED' }),
  ]);
  assert.ok(results.every((r) => !r.error), JSON.stringify(results));
  assertNear((await model()).emaMeanMin, 11, 0.05);
  await assertQueue([c, b, d]);
});

test('ETA-12 a call past its expected length adds zero, not a negative wait', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  await call('callNext', doctor);
  await backdateCall(25);
  await joinInOrder([d]);
  assert.deepEqual(await emas(), [0, 10, 20]);
});

test('ETA-X1 state from before Step 04 is upgraded; invalid settings are refused', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  const patch = (mask, fields) =>
    send('PATCH', `${DOCS}/systemState/mainDoctor?${mask.map((m) => `updateMask.fieldPaths=${m}`).join('&')}`, {
      token: 'owner', body: { fields },
    });
  await patch(['prediction', 'demonstrationMeanMin'], { demonstrationMeanMin: { integerValue: '8' } });
  await joinInOrder([a, b]);
  assert.deepEqual(await emas(), [0, 8]);
  await call('callNext', doctor);
  await call('completeCall', doctor);
  const saved = await model();
  assert.deepEqual([saved.baselineMeanMin, saved.alpha, saved.completedCallCount], [8, 0.1, 1]);
  await patch(['prediction.alpha'], { prediction: { mapValue: { fields: { alpha: { integerValue: '5' } } } } });
  const events = (await eventTypes()).length;
  assert.equal((await call('joinQueue', a)).error, 'FAILED_PRECONDITION');
  assert.equal((await eventTypes()).length, events);
});

test('P02A-T04/T05 the public summary counts waiting patients and previews a new arrival', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  const summary = async () => {
    const [{ waitingCount, estimatedWaitForNewArrival }] = await list('queueSummary');
    return [waitingCount, estimatedWaitForNewArrival];
  };
  await joinInOrder([a, b, c]);
  assert.deepEqual(await summary(), [3, 30]);
  await call('cancelQueue', c);
  assert.deepEqual(await summary(), [2, 20]);
  // The called patient is not waiting, but the time left in the call counts.
  await call('callNext', doctor);
  let [count, wait] = await summary();
  assert.equal(count, 1);
  assertNear(wait, 20, 0.1);
  // The preview is what the next patient then gets.
  await joinInOrder([d]);
  assertNear((await emas())[1], wait, 0.1);
  // Past the expected length nobody can say, so it never promises zero.
  await call('cancelQueue', d);
  await backdateCall(20);
  await call('cancelQueue', b);
  assert.deepEqual(await summary(), [0, null]);
  await call('completeCall', doctor);
  assert.deepEqual(await summary(), [0, 0]);
  // Only totals: no patient, entry or model details.
  assert.deepEqual(
    Object.keys((await list('queueSummary'))[0]).sort(),
    ['estimatedWaitForNewArrival', 'id', 'isOnline', 'updatedAt', 'waitingCount'],
  );
});
