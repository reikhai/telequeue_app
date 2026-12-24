// Runs against the local emulators only. From the project root:
//   firebase emulators:exec --only auth,firestore,functions \
//     --project demo-telequeue "npm --prefix functions test"
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import {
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

test('S02-T01 Patient A joins: one WAITING entry at position 1', async () => {
  const a = await user('PATIENT');
  const result = await call('joinQueue', a);
  assert.equal(result.position, 1);
  const queue = await list('queueEntries');
  assert.equal(queue.length, 1);
  assert.equal(queue[0].id, result.entryId);
  assert.deepEqual(
    [queue[0].patientId, queue[0].state, queue[0].arrivalSequence, queue[0].position, queue[0].etaMinutes],
    [a.uid, 'WAITING', 1, 1, 0],
  );
  assert.equal((await list('activeQueueByPatient'))[0].entryId, result.entryId);
});

test('S02-T02 repeated or simultaneous join by one patient: only one entry', async () => {
  const a = await user('PATIENT');
  const results = await Promise.all([1, 2, 3, 4].map(() => call('joinQueue', a)));
  assert.equal(results.filter((r) => r.entryId).length, 1);
  assert.equal(results.filter((r) => r.error === 'ALREADY_EXISTS').length, 3);
  assert.equal((await list('queueEntries')).length, 1);
  assert.deepEqual(await eventTypes(), ['JOIN']);
});

test('S02-T03 A, B, C are ordered by server sequence', async () => {
  const people = await patients(3);
  await joinInOrder(people);
  await assertQueue(people);
  assert.deepEqual((await waiting()).map((e) => e.arrivalSequence), [1, 2, 3]);
});

test('S02-T03b 8 simultaneous joins get unique, gap-free sequences', async () => {
  const people = await patients(8);
  const results = await Promise.all(people.map((p) => call('joinQueue', p)));
  assert.ok(results.every((r) => r.entryId), JSON.stringify(results));
  const queue = await waiting();
  assert.deepEqual(queue.map((e) => e.position), [1, 2, 3, 4, 5, 6, 7, 8]);
  assert.deepEqual(queue.map((e) => e.arrivalSequence), [1, 2, 3, 4, 5, 6, 7, 8]);
});

test('S02-T04 B cancels while WAITING: C moves up', async () => {
  const [a, b, c] = await patients(3);
  await joinInOrder([a, b, c]);
  assert.deepEqual(await call('cancelQueue', b), { cancelled: true });
  await assertQueue([a, c]);
  const entry = (await list('queueEntries')).find((e) => e.patientId === b.uid);
  assert.deepEqual([entry.state, entry.position, entry.etaMinutes], ['CANCELLED', null, null]);
});

test("S02-T05 a patient cannot cancel A's entry", async () => {
  const [a, b] = await patients(2);
  const { entryId } = await call('joinQueue', a);
  // B has no entry; naming A's must not help. Then the same with an entry of B's own.
  assert.equal((await call('cancelQueue', b, { entryId, uid: a.uid })).error, 'NOT_FOUND');
  await joinInOrder([b]);
  await call('cancelQueue', b, { entryId, uid: a.uid });
  await assertQueue([a]);
});

test('S02-T06 role checks: patients cannot use doctor actions, or the reverse', async () => {
  const [a] = await patients(1);
  const [doctor, noProfile] = [await user('DOCTOR'), await user(null)];
  await joinInOrder([a]);
  assert.equal((await call('callNext', a)).error, 'PERMISSION_DENIED');
  assert.equal((await call('completeCall', a)).error, 'FAILED_PRECONDITION'); // waiting, no call
  for (const action of ['callNext', 'completeCall']) {
    assert.equal((await call(action, noProfile)).error, 'PERMISSION_DENIED');
  }
  for (const action of ['joinQueue', 'cancelQueue']) {
    assert.equal((await call(action, doctor)).error, 'PERMISSION_DENIED');
  }
  for (const action of ['joinQueue', 'cancelQueue', 'callNext', 'completeCall']) {
    assert.equal((await call(action, null)).error, 'UNAUTHENTICATED');
  }
  await assertQueue([a]);
  assert.equal((await queueState()).activeEntryId, null);
});

test('S02-T07 doctor calls next: the first WAITING entry becomes IN_CALL', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  assert.equal((await call('callNext', doctor)).error, 'FAILED_PRECONDITION'); // empty queue
  await joinInOrder([a, b, c]);
  const { entryId } = await call('callNext', doctor);
  const entry = (await list('queueEntries')).find((e) => e.id === entryId);
  assert.deepEqual([entry.patientId, entry.state, entry.position], [a.uid, 'IN_CALL', null]);
  assert.ok(entry.callStartedAt);
  await assertQueue([b, c]);
  assert.equal((await queueState()).activeEntryId, entryId);
  const [consultation] = await list('consultations');
  assert.deepEqual([consultation.entryId, consultation.doctorId, consultation.endAt], [entryId, doctor.uid, null]);
  // The called patient can neither leave nor join again.
  assert.equal((await call('cancelQueue', a)).error, 'FAILED_PRECONDITION');
  assert.equal((await call('joinQueue', a)).error, 'ALREADY_EXISTS');
});

test('S02-T08 calling next during a call is rejected', async () => {
  const people = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder(people);
  await call('callNext', doctor);
  assert.equal((await call('callNext', doctor)).error, 'FAILED_PRECONDITION');
  assert.equal((await list('queueEntries')).filter((e) => e.state === 'IN_CALL').length, 1);
  await assertQueue([people[1]]);
});

test('S02-T09 completing a call stores times and duration', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const { entryId } = await call('callNext', doctor);
  await new Promise((resolve) => setTimeout(resolve, 1200));
  // A duration sent by the client must be ignored.
  const result = await call('completeCall', doctor, { durationMinutes: 99 });
  assert.equal(result.entryId, entryId);
  assert.ok(result.durationMinutes >= 0.02 && result.durationMinutes < 1, String(result.durationMinutes));
  const entry = (await list('queueEntries')).find((e) => e.id === entryId);
  const [consultation] = await list('consultations');
  assert.equal(entry.state, 'COMPLETED');
  assert.ok(entry.callEndedAt > entry.callStartedAt);
  assert.equal(entry.durationMinutes, result.durationMinutes);
  assert.equal(consultation.durationMinutes, result.durationMinutes);
  assert.equal(consultation.endAt, entry.callEndedAt);
  assert.equal((await queueState()).activeEntryId, null);
  assert.equal((await call('completeCall', doctor)).error, 'FAILED_PRECONDITION');
  assert.deepEqual(await eventTypes(), ['JOIN', 'JOIN', 'CALL_START', 'CALL_END']);
  await joinInOrder([a]); // free to join again, at the back
  await assertQueue([b, a]);
});

test('the called patient can hang up, which completes the call once; nobody else can', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const { entryId } = await call('callNext', doctor);
  // A waiting patient cannot end it, also when naming the entry.
  assert.equal((await call('completeCall', b, { entryId })).error, 'PERMISSION_DENIED');
  assert.equal((await queueState()).activeEntryId, entryId);
  // Both hang up at the same moment.
  const results = await Promise.all([call('completeCall', a), call('completeCall', doctor)]);
  assert.deepEqual(results.map((result) => result.error ?? result.entryId).sort(), [entryId, 'FAILED_PRECONDITION'].sort());
  const entry = (await list('queueEntries')).find((e) => e.id === entryId);
  assert.equal(entry.state, 'COMPLETED');
  assert.equal((await queueState()).prediction.completedCallCount, 1);
  assert.deepEqual(await eventTypes(), ['JOIN', 'JOIN', 'CALL_START', 'CALL_END']);
  // A late repeat cannot end the next patient's call.
  const next = await call('callNext', doctor);
  assert.equal((await call('completeCall', a)).error, 'PERMISSION_DENIED');
  assert.equal((await queueState()).activeEntryId, next.entryId);
  assert.equal((await call('completeCall', b)).entryId, next.entryId);
  await assertQueue([]);
});

test('S02-T10 clients cannot write anything, and read only what they should', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  const { entryId } = await call('joinQueue', a);
  await joinInOrder([b]);
  await call('callNext', doctor);
  const request = async (who, method, path, body) =>
    (await send(method, `${DOCS}/${path}`, { token: who?.token, body })).status;
  const body = { fields: { role: { stringValue: 'DOCTOR' } } };
  const paths = [
    `users/${a.uid}`, `activeQueueByPatient/${a.uid}`, `queueEntries/${entryId}`,
    'queueEntries/forged', 'systemState/mainDoctor', `consultations/${entryId}`,
    'auditEvents/0000000001', 'queueSummary/mainDoctor',
  ];
  for (const who of [a, doctor]) {
    for (const path of paths) {
      assert.equal(await request(who, 'PATCH', path, body), 403, `write ${path}`);
      assert.equal(await request(who, 'DELETE', path), 403, `delete ${path}`);
    }
  }
  const canRead = async (who, path) => (await request(who, 'GET', path)) === 200;
  const expected = [
    // path, owner A, other patient B, doctor
    [`users/${a.uid}`, true, false, false],
    [`activeQueueByPatient/${a.uid}`, true, false, false],
    [`queueEntries/${entryId}`, true, false, true],
    ['queueEntries', false, false, true],
    ['systemState/mainDoctor', false, false, true],
    [`consultations/${entryId}`, false, false, true],
    ['auditEvents/0000000001', false, false, false],
    ['queueSummary/mainDoctor', true, true, true],
  ];
  for (const [path, owner, other, asDoctor] of expected) {
    assert.deepEqual(
      [await canRead(a, path), await canRead(b, path), await canRead(doctor, path)],
      [owner, other, asDoctor],
      path,
    );
    assert.equal(await canRead(null, path), false, `signed out ${path}`);
  }
});

test('S02-T11 simultaneous callNext: only one call starts', async () => {
  const people = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder(people);
  const results = await Promise.all([1, 2, 3, 4].map(() => call('callNext', doctor)));
  assert.equal(results.filter((r) => r.entryId).length, 1, JSON.stringify(results));
  assert.equal(results.filter((r) => r.error === 'FAILED_PRECONDITION').length, 3);
  assert.equal((await list('consultations')).length, 1);
  await assertQueue(people.slice(1));
});

test('S02-T13 repeated cancellation changes nothing more', async () => {
  const [a, b, c] = await patients(3);
  await joinInOrder([a, b, c]);
  const results = await Promise.all([1, 2, 3].map(() => call('cancelQueue', b)));
  assert.equal(results.filter((r) => r.cancelled).length, 1);
  assert.equal(results.filter((r) => r.error === 'NOT_FOUND').length, 2);
  await assertQueue([a, c]);
  assert.equal((await eventTypes()).filter((type) => type === 'CANCEL').length, 1);
});

test('S02-X1 join, cancel and callNext at once keep the queue consistent', async () => {
  const early = await patients(3);
  const late = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder(early);
  const results = await Promise.all([
    call('callNext', doctor),
    call('cancelQueue', early[1]),
    ...late.map((p) => call('joinQueue', p)),
  ]);
  assert.ok(results.every((r) => !r.error), JSON.stringify(results));
  const all = await list('queueEntries');
  const byArrival = all
    .filter((e) => e.state === 'WAITING')
    .sort((x, y) => x.arrivalSequence - y.arrivalSequence);
  assert.equal(byArrival.length, 4);
  await assertQueue(byArrival.map((e) => ({ uid: e.patientId })));
  assert.equal(all.find((e) => e.state === 'IN_CALL').patientId, early[0].uid);
  const sequences = (await list('auditEvents')).map((e) => e.eventSequence).sort((x, y) => x - y);
  assert.deepEqual(sequences, [1, 2, 3, 4, 5, 6, 7, 8]);
});

test('S02-X2 a full queue and a missing state document are refused', async () => {
  const [a] = await patients(1);
  const ids = Array.from({ length: 30 }, (_, i) => ({ stringValue: `x${i}` }));
  await send('PATCH', `${DOCS}/systemState/mainDoctor?updateMask.fieldPaths=waitingEntryIds`, {
    token: 'owner', body: { fields: { waitingEntryIds: { arrayValue: { values: ids } } } },
  });
  assert.equal((await call('joinQueue', a)).error, 'RESOURCE_EXHAUSTED');
  await send('DELETE', `${DOCS}/systemState/mainDoctor`, { token: 'owner' });
  assert.equal((await call('joinQueue', a)).error, 'FAILED_PRECONDITION');
});
