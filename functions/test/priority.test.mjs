// Priority Review tests (Step 03). See queue.test.mjs for how to run them.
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

/** resetQueue also erases profiles, so put this one back. */
const restoreRole = (person) =>
  send('PATCH', `${DOCS}/users/${person.uid}`, {
    token: 'owner', body: { fields: { role: { stringValue: 'DOCTOR' } } },
  });
const review = (who, requestId, decision) =>
  call('reviewPriority', who, { requestId, decision });
const entryOf = async (person) =>
  (await list('queueEntries')).find((e) => e.patientId === person.uid);
const statuses = async () => (await list('priorityRequests')).map((r) => r.status);

async function request(person) {
  const result = await call('requestPriority', person);
  assert.equal(result.status, 'PENDING', JSON.stringify(result));
  return result.requestId;
}

test('PR-T01 a request is PENDING and changes neither order nor ETA', async () => {
  const [a, b, outsider] = await patients(3);
  assert.equal((await call('requestPriority', outsider)).error, 'FAILED_PRECONDITION');
  await joinInOrder([a, b]);
  const results = await Promise.all([1, 2, 3].map(() => call('requestPriority', b)));
  assert.equal(results.filter((r) => r.status === 'PENDING').length, 1);
  assert.equal(results.filter((r) => r.error === 'ALREADY_EXISTS').length, 2);
  await assertQueue([a, b]);
  const [saved] = await list('priorityRequests');
  const entry = await entryOf(b);
  assert.deepEqual(
    [saved.requestId, saved.entryId, saved.patientId, saved.status, saved.decidedBy, saved.note],
    [saved.id, entry.id, b.uid, 'PENDING', null, 'SIMULATION_ONLY'],
  );
  assert.deepEqual([entry.priorityRequestId, entry.priorityTier], [saved.id, 'NORMAL']);
  assert.deepEqual(await eventTypes(), ['JOIN', 'JOIN', 'PRIORITY_REQUEST']);
});

test('PR-T02 only a doctor can decide, and only with valid input', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const id = await request(b);
  assert.equal((await review(a, id, 'APPROVED')).error, 'PERMISSION_DENIED');
  assert.equal((await review(b, id, 'APPROVED')).error, 'PERMISSION_DENIED');
  assert.equal((await review(await user(null), id, 'APPROVED')).error, 'PERMISSION_DENIED');
  assert.equal((await review(null, id, 'APPROVED')).error, 'UNAUTHENTICATED');
  assert.equal((await call('requestPriority', doctor)).error, 'PERMISSION_DENIED');
  for (const [badId, badDecision] of [[id, 'URGENT'], [id, undefined], ['', 'APPROVED'], ['a/b', 'APPROVED'], [5, 'APPROVED']]) {
    assert.equal((await review(doctor, badId, badDecision)).error, 'INVALID_ARGUMENT');
  }
  assert.equal((await review(doctor, 'unknown', 'APPROVED')).error, 'FAILED_PRECONDITION');
  assert.deepEqual(await statuses(), ['PENDING']);
  await assertQueue([a, b]);
});

test('PR-T03 approval moves B ahead of A; later joins stay behind', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const id = await request(b);
  const result = await review(doctor, id, 'APPROVED');
  assert.deepEqual([result.status, result.approvalSequence], ['APPROVED', 1]);
  await assertQueue([b, a]);
  const [saved] = await list('priorityRequests');
  assert.deepEqual([saved.status, saved.decidedBy, saved.approvalSequence], ['APPROVED', doctor.uid, 1]);
  assert.ok(saved.decidedAt >= saved.requestedAt);
  await joinInOrder([c]);
  await assertQueue([b, a, c]);
  // Worked example, section 10: the doctor then calls B.
  assert.equal((await call('callNext', doctor)).entryId, (await entryOf(b)).id);
  await assertQueue([a, c]);
});

test('PR-T04 rejection keeps the normal place, with no second request', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c, d]);
  await review(doctor, await request(d), 'APPROVED');
  const result = await review(doctor, await request(b), 'REJECTED');
  assert.deepEqual([result.status, result.approvalSequence], ['REJECTED', null]);
  await assertQueue([d, a, b, c]);
  assert.equal((await entryOf(b)).priorityTier, 'NORMAL');
  assert.equal((await call('requestPriority', b)).error, 'ALREADY_EXISTS');
  // A new visit is a new entry, so it may ask again.
  await call('cancelQueue', b);
  await joinInOrder([b]);
  await request(b);
});

test('PR-T05 approval during a call never interrupts it', async () => {
  const [a, c, b] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, c, b]);
  const ofA = await request(a);
  await call('callNext', doctor);
  const active = (await queueState()).activeEntryId;
  await review(doctor, await request(b), 'APPROVED');
  assert.equal((await entryOf(a)).state, 'IN_CALL');
  assert.equal((await queueState()).activeEntryId, active);
  await assertQueue([b, c]);
  assert.equal((await call('callNext', doctor)).error, 'FAILED_PRECONDITION');
  // Once called or completed, A can neither ask nor be decided on.
  assert.equal((await review(doctor, ofA, 'APPROVED')).error, 'FAILED_PRECONDITION');
  await call('completeCall', doctor);
  assert.equal((await review(doctor, ofA, 'APPROVED')).error, 'FAILED_PRECONDITION');
  assert.equal((await call('requestPriority', a)).error, 'FAILED_PRECONDITION');
  assert.equal((await call('callNext', doctor)).entryId, (await entryOf(b)).id);
  assert.equal((await call('requestPriority', b)).error, 'FAILED_PRECONDITION');
});

test('PR-T06 the earlier approval comes first, whatever the arrival order', async () => {
  const [a, b, c, d] = await patients(4);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c, d]);
  const ofB = await request(b);
  const ofD = await request(d);
  await review(doctor, ofD, 'APPROVED');
  await review(doctor, ofB, 'APPROVED');
  await assertQueue([d, b, a, c]);
  assert.deepEqual((await waiting()).map((e) => e.approvalSequence), [1, 2, null, null]);
});

test('PR-T06b two doctors approving at once get unique, ordered sequences', async () => {
  const people = await patients(5);
  const doctors = await Promise.all([user('DOCTOR'), user('DOCTOR')]);
  await joinInOrder(people);
  const ids = [];
  for (const person of people.slice(1)) ids.push(await request(person));
  const results = await Promise.all(ids.map((id, i) => review(doctors[i % 2], id, 'APPROVED')));
  assert.deepEqual(results.map((r) => r.approvalSequence).sort(), [1, 2, 3, 4], JSON.stringify(results));
  const queue = await waiting();
  assert.deepEqual(queue.map((e) => e.approvalSequence), [1, 2, 3, 4, null]);
  await assertQueue(queue.map((e) => ({ uid: e.patientId })));
});

test('PR-T07 an approved patient cancels: the rest move up', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  const ofA = await request(a);
  await review(doctor, await request(c), 'APPROVED');
  await assertQueue([c, a, b]);
  assert.deepEqual(await call('cancelQueue', c), { cancelled: true });
  await assertQueue([a, b]);
  await call('cancelQueue', a);
  assert.equal((await review(doctor, ofA, 'APPROVED')).error, 'FAILED_PRECONDITION');
  await assertQueue([b]);
});

test('PR-T08 repeated or simultaneous decisions: one decision, one audit event', async () => {
  const [a, b] = await patients(2);
  const doctors = await Promise.all([user('DOCTOR'), user('DOCTOR')]);
  await joinInOrder([a, b]);
  const id = await request(b);
  const decisions = ['APPROVED', 'REJECTED', 'APPROVED', 'REJECTED'];
  const results = await Promise.all(decisions.map((d, i) => review(doctors[i % 2], id, d)));
  const won = results.filter((r) => r.status);
  assert.equal(won.length, 1, JSON.stringify(results));
  assert.equal(results.filter((r) => r.error === 'FAILED_PRECONDITION').length, 3);
  assert.equal((await review(doctors[0], id, 'APPROVED')).error, 'FAILED_PRECONDITION');
  assert.deepEqual(await statuses(), [won[0].status]);
  await assertQueue(won[0].status === 'APPROVED' ? [b, a] : [a, b]);
  const events = await eventTypes();
  assert.deepEqual(events.slice(0, 3), ['JOIN', 'JOIN', 'PRIORITY_REQUEST']);
  assert.deepEqual(events.slice(3), [won[0].status === 'APPROVED' ? 'PRIORITY_APPROVE' : 'PRIORITY_REJECT']);
});

test('PR-X1 approve and cancel at once: no ghost entry', async () => {
  const doctor = await user('DOCTOR');
  for (let round = 0; round < 5; round++) {
    await resetQueue();
    await restoreRole(doctor);
    const [a, b] = await patients(2);
    await joinInOrder([a, b]);
    const id = await request(b);
    const [approved, cancelled] = await Promise.all([
      review(doctor, id, 'APPROVED'), call('cancelQueue', b),
    ]);
    assert.deepEqual(cancelled, { cancelled: true });
    assert.ok(approved.status === 'APPROVED' || approved.error === 'FAILED_PRECONDITION', JSON.stringify(approved));
    assert.deepEqual(await statuses(), [approved.status ?? 'PENDING']);
    assert.equal((await entryOf(b)).state, 'CANCELLED');
    await assertQueue([a]);
  }
});

test('PR-X2 approve and callNext at once: the result matches the audit order', async () => {
  const doctor = await user('DOCTOR');
  for (let round = 0; round < 5; round++) {
    await resetQueue();
    await restoreRole(doctor);
    const [a, b, c] = await patients(3);
    await joinInOrder([a, b, c]);
    const id = await request(c);
    const [approved, called] = await Promise.all([
      review(doctor, id, 'APPROVED'), call('callNext', doctor),
    ]);
    assert.equal(approved.status, 'APPROVED', JSON.stringify(approved));
    assert.ok(called.entryId, JSON.stringify(called));
    const approvedFirst = (await eventTypes())[4] === 'PRIORITY_APPROVE';
    const [active, rest] = approvedFirst ? [c, [a, b]] : [a, [c, b]];
    assert.equal((await entryOf(active)).state, 'IN_CALL');
    assert.equal(called.entryId, (await entryOf(active)).id);
    await assertQueue(rest);
  }
});

test('PR-X3 clients cannot write priority data or list requests', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const id = await request(b);
  const entryId = (await entryOf(b)).id;
  const status = async (who, method, path, field) =>
    (await send(method, `${DOCS}/${path}`, {
      token: who?.token,
      body: field && { fields: { [field]: { stringValue: 'APPROVED' } } },
    })).status;
  for (const who of [b, doctor]) {
    assert.equal(await status(who, 'PATCH', `priorityRequests/${id}`, 'status'), 403);
    assert.equal(await status(who, 'PATCH', `priorityRequests/${id}?updateMask.fieldPaths=status`, 'status'), 403);
    assert.equal(await status(who, 'PATCH', `queueEntries/${entryId}?updateMask.fieldPaths=priorityTier`, 'priorityTier'), 403);
    assert.equal(await status(who, 'PATCH', 'priorityRequests/forged', 'status'), 403);
    assert.equal(await status(who, 'DELETE', `priorityRequestByEntry/${entryId}`), 403);
    assert.equal(await status(who, 'GET', `priorityRequestByEntry/${entryId}`), 403);
  }
  // [own patient, other patient, doctor, signed out]
  const readers = [b, a, doctor, null];
  const reads = (path) => Promise.all(readers.map((who) => status(who, 'GET', path)));
  assert.deepEqual(await reads(`priorityRequests/${id}`), [200, 403, 200, 403]);
  assert.deepEqual(await reads('priorityRequests'), [403, 403, 200, 403]);
});

test('PR-X4 entries and state from before Step 03 count as normal', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const remove = (path, fields) =>
    send('PATCH', `${DOCS}/${path}?${fields.map((f) => `updateMask.fieldPaths=${f}`).join('&')}`, {
      token: 'owner', body: { fields: {} },
    });
  await remove('systemState/mainDoctor', ['nextApprovalSequence']);
  for (const { id } of await waiting()) {
    await remove(`queueEntries/${id}`, ['priorityTier', 'approvalSequence', 'priorityRequestId']);
  }
  assert.equal((await review(doctor, await request(b), 'APPROVED')).approvalSequence, 1);
  await assertQueue([b, a]);
});

test('PR-X5 every event type gets a unique, gap-free sequence', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  await review(doctor, await request(b), 'APPROVED');
  await review(doctor, await request(c), 'REJECTED');
  await call('callNext', doctor);
  await call('cancelQueue', a);
  await call('completeCall', doctor);
  assert.deepEqual(await eventTypes(), [
    'JOIN', 'JOIN', 'JOIN', 'PRIORITY_REQUEST', 'PRIORITY_APPROVE',
    'PRIORITY_REQUEST', 'PRIORITY_REJECT', 'CALL_START', 'CANCEL', 'CALL_END',
  ]);
  const events = await list('auditEvents');
  assert.deepEqual(
    events.map((e) => e.eventSequence).sort((x, y) => x - y),
    [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
  );
  const approval = events.find((e) => e.eventType === 'PRIORITY_APPROVE');
  assert.equal(approval.actorId, doctor.uid);
  assert.equal(approval.actorRole, 'DOCTOR');
  assert.ok(approval.serverTime);
});

test('AR-T01 the audit names who reviewed and in which role (NFR07)', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  await review(doctor, await request(a), 'REJECTED');
  await review(doctor, await request(b), 'APPROVED');
  const events = (await list('auditEvents')).sort((x, y) => x.eventSequence - y.eventSequence);
  assert.deepEqual(
    events.map((e) => [e.eventType, e.actorId, e.actorRole]),
    [
      ['JOIN', a.uid, 'PATIENT'], ['JOIN', b.uid, 'PATIENT'],
      ['PRIORITY_REQUEST', a.uid, 'PATIENT'], ['PRIORITY_REJECT', doctor.uid, 'DOCTOR'],
      ['PRIORITY_REQUEST', b.uid, 'PATIENT'], ['PRIORITY_APPROVE', doctor.uid, 'DOCTOR'],
    ],
  );
});

test('AR-T02 a role sent by the app is ignored', async () => {
  const [a] = await patients(1);
  await call('joinQueue', a, { actorRole: 'DOCTOR', role: 'DOCTOR' });
  const [event] = await list('auditEvents');
  assert.equal(event.actorRole, 'PATIENT');
});
