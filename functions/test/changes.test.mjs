// Why a waiting patient's place or wait changed (questionnaire Q8 and Q12).
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { assertNear, call, DOCS, joinInOrder, list, patients, queueState, resetQueue, send, user } from './helpers.mjs';

beforeEach(resetQueue);

const changeOf = async (person) =>
  (await list('queueEntries')).find((e) => e.patientId === person.uid).lastChange;

async function assertChange(person, reason, placesMoved, wait) {
  const change = await changeOf(person);
  assert.deepEqual([change?.reason, change?.placesMoved], [reason, placesMoved]);
  assertNear(change.waitChangeMinutes, wait, 0.1);
  assert.equal(change.eventSequence, (await queueState()).nextEventSequence);
}

/** Moves the active call's start into the past. */
async function backdate(minutes) {
  const { activeEntryId } = await queueState();
  const startAt = { timestampValue: new Date(Date.now() - minutes * 60_000).toISOString() };
  await send('PATCH', `${DOCS}/consultations/${activeEntryId}?updateMask.fieldPaths=startAt`, {
    token: 'owner', body: { fields: { startAt } },
  });
}

test('QC-T01 a patient leaves: only those behind are told', async () => {
  const [a, b, c] = await patients(3);
  await joinInOrder([a, b, c]);
  assert.equal(await changeOf(c), null); // joining behind someone is not a change
  await call('cancelQueue', b);
  assert.equal(await changeOf(a), null);
  await assertChange(c, 'PATIENT_LEFT', 1, -10);
});

test('QC-T02 the next patient is called: one place up, the same wait', async () => {
  const [a, b] = await patients(2);
  await joinInOrder([a, b]);
  await call('callNext', await user('DOCTOR'));
  await assertChange(b, 'PATIENT_CALLED', 1, 0);
});

test('QC-T03 approval: the overtaken and the approved patient get their own reason', async () => {
  const [a, b, c, d] = await patients(4);
  await joinInOrder([a, b, c, d]);
  const { requestId } = await call('requestPriority', c);
  assert.equal(await changeOf(a), null); // asking changes nothing
  await call('reviewPriority', await user('DOCTOR'), { requestId, decision: 'APPROVED' });
  await assertChange(a, 'PRIORITY_APPROVED', -1, 10);
  await assertChange(b, 'PRIORITY_APPROVED', -1, 10);
  await assertChange(c, 'OWN_PRIORITY_APPROVED', 2, -20);
  assert.equal(await changeOf(d), null);
});

test('QC-T04 a call far from the expected length: told only from 5 minutes', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b, c]);
  await call('callNext', doctor);
  await backdate(2); // 8 minutes early
  await call('completeCall', doctor);
  await assertChange(b, 'CALL_LENGTH', 0, -8);
  // B's call takes about as long as expected, so C keeps the last real change.
  await call('callNext', doctor);
  const before = await changeOf(c);
  assert.equal(before.reason, 'PATIENT_CALLED');
  await backdate(9);
  await call('completeCall', doctor);
  assert.deepEqual(await changeOf(c), before);
});

test('QC-T05 the doctor going offline and back is not a queue change', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  await call('setDoctorOnline', doctor, { isOnline: false });
  await call('setDoctorOnline', doctor, { isOnline: true });
  assert.equal(await changeOf(a), null);
});
