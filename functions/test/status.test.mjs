// The doctor's simulated online/offline status (Proposal section 5.2).
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import {
  assertQueue, call, DOCS, eventTypes, joinInOrder, list, patients, queueState, resetQueue, send, user, waiting,
} from './helpers.mjs';

beforeEach(resetQueue);

const setOnline = (who, isOnline) => call('setDoctorOnline', who, { isOnline });
const summary = async () => (await list('queueSummary'))[0];

test('DS-T01 offline: nobody can join or be called, and waiting patients keep their places', async () => {
  const [a, b, c] = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  assert.deepEqual(await setOnline(doctor, false), { isOnline: false });
  assert.equal((await call('joinQueue', c)).error, 'FAILED_PRECONDITION');
  assert.equal((await call('callNext', doctor)).error, 'FAILED_PRECONDITION');
  await assertQueue([a, b]);
  const { isOnline, waitingCount, estimatedWaitForNewArrival } = await summary();
  assert.deepEqual([isOnline, waitingCount, estimatedWaitForNewArrival], [false, 2, null]);
});

test('DS-T02 a waiting patient can still cancel while the doctor is offline', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  await setOnline(doctor, false);
  assert.deepEqual(await call('cancelQueue', a), { cancelled: true });
  await assertQueue([b]);
  assert.equal((await summary()).isOnline, false);
});

test('DS-T03 back online: joining and calling work, with fresh estimates and the same EMA', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  const { prediction } = await queueState();
  await setOnline(doctor, false);
  const before = (await waiting())[0].etaCalculatedAt;
  assert.deepEqual(await setOnline(doctor, true), { isOnline: true });
  assert.ok(Date.parse((await waiting())[0].etaCalculatedAt) > Date.parse(before));
  assert.deepEqual((await queueState()).prediction, prediction);
  await joinInOrder([b]);
  await assertQueue([a, b]);
  assert.ok((await call('callNext', doctor)).entryId);
  assert.deepEqual(await eventTypes(), ['JOIN', 'DOCTOR_OFFLINE', 'DOCTOR_ONLINE', 'JOIN', 'CALL_START']);
});

test('DS-T04 the doctor cannot go offline during a call', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  await call('callNext', doctor);
  assert.equal((await setOnline(doctor, false)).error, 'FAILED_PRECONDITION');
  await call('completeCall', doctor);
  assert.deepEqual(await setOnline(doctor, false), { isOnline: false });
});

test('DS-T05 only a doctor can change it, with a valid value', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  assert.equal((await setOnline(a, false)).error, 'PERMISSION_DENIED');
  assert.equal((await setOnline(null, false)).error, 'UNAUTHENTICATED');
  assert.equal((await setOnline(doctor, 'no')).error, 'INVALID_ARGUMENT');
  assert.deepEqual(await eventTypes(), []);
});

test('DS-T06 repeated requests make one event', async () => {
  const doctor = await user('DOCTOR');
  await Promise.all([1, 2, 3].map(() => setOnline(doctor, false)));
  assert.deepEqual(await eventTypes(), ['DOCTOR_OFFLINE']);
});

test('DS-T07 going offline and calling next together: never offline with a call', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  const results = await Promise.all([setOnline(doctor, false), call('callNext', doctor)]);
  assert.equal(results.filter((r) => r.error === 'FAILED_PRECONDITION').length, 1);
  const state = await queueState();
  assert.equal(state.activeEntryId === null, state.isOnline === false);
});

/** Moves the doctor's last report into the past. */
const lastSeen = (secondsAgo) => send('PATCH', `${DOCS}/doctorPresence/mainDoctor`, {
  token: 'owner',
  body: { fields: { lastSeenAt: { timestampValue: new Date(Date.now() - secondsAgo * 1000).toISOString() } } },
});

test('DS-T13 no reports for 45 s: offline, once, until the app reports again', async () => {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  assert.deepEqual(await call('doctorHeartbeat', doctor), { isOnline: true });
  await lastSeen(35);
  assert.deepEqual(await call('checkDoctorPresence', a), { isOnline: true });
  await lastSeen(50);
  // Refused even before anyone has noticed.
  assert.equal((await call('joinQueue', b)).error, 'FAILED_PRECONDITION');
  await Promise.all([a, b, a].map((p) => call('checkDoctorPresence', p)));
  assert.equal((await summary()).isOnline, false);
  await assertQueue([a]);
  assert.deepEqual(await call('doctorHeartbeat', doctor), { isOnline: true });
  assert.equal((await summary()).isOnline, true);
  await joinInOrder([b]);
  assert.deepEqual(await eventTypes(), ['JOIN', 'DOCTOR_OFFLINE', 'DOCTOR_ONLINE', 'JOIN']);
});

test('DS-T14 a doctor who chose offline stays offline while the app reports', async () => {
  const doctor = await user('DOCTOR');
  await setOnline(doctor, false);
  assert.deepEqual(await call('doctorHeartbeat', doctor), { isOnline: false });
  assert.deepEqual(await eventTypes(), ['DOCTOR_OFFLINE']);
});

test('DS-T15 losing contact during a call does not end it; offline follows afterwards', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  await joinInOrder([a]);
  const { entryId } = await call('callNext', doctor);
  await lastSeen(300);
  assert.deepEqual(await call('checkDoctorPresence', a), { isOnline: true });
  assert.equal((await queueState()).activeEntryId, entryId);
  await call('completeCall', a);
  assert.deepEqual(await call('checkDoctorPresence', a), { isOnline: false });
});

test('DS-T16 roles: only a doctor reports, and nobody writes the report directly', async () => {
  const [a] = await patients(1);
  assert.equal((await call('doctorHeartbeat', a)).error, 'PERMISSION_DENIED');
  assert.equal((await call('doctorHeartbeat', null)).error, 'UNAUTHENTICATED');
  assert.equal((await call('checkDoctorPresence', null)).error, 'UNAUTHENTICATED');
  await lastSeen(0);
  const path = `${DOCS}/doctorPresence/mainDoctor`;
  assert.equal((await send('GET', path, { token: a.token })).status, 200);
  assert.equal((await send('DELETE', path, { token: a.token })).status, 403);
});
