// Video access and cleanup (Step 05), against a real local LiveKit server.
// Run with tools/test_backend.sh, which prepares livekit.local.yaml.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { after, before, beforeEach, test } from 'node:test';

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
} from './helpers.mjs';

const LIVEKIT = 'http://127.0.0.1:7880';
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function until(check, message) {
  for (let i = 0; i < 60; i++) {
    if (await check()) return;
    await sleep(250);
  }
  assert.fail(message);
}
const livekitIsUp = () => fetch(LIVEKIT).then(() => true, () => false);

let server;
async function startLivekit() {
  server = spawn('livekit-server', ['--config', 'livekit.local.yaml'], { stdio: 'ignore' });
  await until(livekitIsUp, 'LiveKit did not start');
}
async function stopLivekit() {
  server.kill();
  await until(async () => !(await livekitIsUp()), 'LiveKit did not stop');
}
let ownServer = false;
before(async () => {
  ownServer = !(await livekitIsUp());
  if (ownServer) await startLivekit();
});
after(() => server?.kill());
beforeEach(resetQueue);

const video = (who, entryId) => call('getVideoToken', who, { entryId });
const entryOf = async (person) =>
  (await list('queueEntries')).find((e) => e.patientId === person.uid);
const consultation = async (id) => (await list('consultations')).find((c) => c.id === id);
const mediaStatusIs = (id, status) =>
  until(async () => (await consultation(id)).mediaStatus === status, `never became ${status}`);
/** What the LiveKit server itself says about a token. */
const livekitAnswer = async (token) =>
  (await fetch(`${LIVEKIT}/rtc/validate?access_token=${token}&protocol=16`)).status;
const claims = (token) => JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));

/** A is in a call with the doctor; B is waiting. */
async function startCall() {
  const [a, b] = await patients(2);
  const doctor = await user('DOCTOR');
  await joinInOrder([a, b]);
  const { entryId } = await call('callNext', doctor);
  return { a, b, doctor, entryId };
}

test('VID-T01 a waiting patient gets no token', async () => {
  const [a] = await patients(1);
  const doctor = await user('DOCTOR');
  const { entryId } = await call('joinQueue', a);
  assert.equal((await video(a, entryId)).error, 'FAILED_PRECONDITION');
  assert.equal((await video(doctor, entryId)).error, 'FAILED_PRECONDITION');
});

test('VID-T02 the called patient and the doctor get tokens for that room only', async () => {
  const { a, doctor, entryId } = await startCall();
  const saved = await consultation(entryId);
  assert.deepEqual([saved.roomName, saved.mediaStatus, saved.mediaClosedAt], [`telequeue-${entryId}`, 'ACTIVE', null]);
  for (const [who, name] of [[a, 'Simulated Patient'], [doctor, 'Simulated Doctor']]) {
    // A role or room sent by the client is ignored.
    const result = await call('getVideoToken', who, { entryId, role: 'DOCTOR', roomName: 'other' });
    assert.equal(result.entryId, entryId, JSON.stringify(result.error));
    const token = claims(result.token);
    assert.deepEqual([token.sub, token.name], [who.uid, name]);
    assert.deepEqual(token.video, {
      roomJoin: true, room: `telequeue-${entryId}`, canPublish: true, canSubscribe: true, canPublishData: false,
    });
    assert.ok(token.exp - Date.now() / 1000 <= 300);
    assert.equal(await livekitAnswer(result.token), 200);
  }
  // Nothing secret is stored.
  assert.ok(!JSON.stringify(await consultation(entryId)).includes('eyJ'));
});

test("VID-T03/T04 nobody else gets a token for A's call", async () => {
  const { b, entryId } = await startCall();
  const others = [b, await user('PATIENT'), await user('DOCTOR'), await user(null)];
  for (const who of others) {
    assert.equal((await video(who, entryId)).error, 'PERMISSION_DENIED');
  }
  assert.equal((await video(b, (await entryOf(b)).id)).error, 'FAILED_PRECONDITION');
});

test('VID-T05 a second callNext is rejected and changes nothing', async () => {
  const { b, doctor, entryId } = await startCall();
  assert.equal((await call('callNext', doctor)).error, 'FAILED_PRECONDITION');
  assert.equal((await queueState()).activeEntryId, entryId);
  assert.equal((await list('consultations')).length, 1);
  await assertQueue([b]);
});

test('VID-T10/T11/T13/T14 completion ends the call once and closes the room', async () => {
  const { a, b, doctor, entryId } = await startCall();
  const { token } = await video(a, entryId);
  assert.equal((await call('completeCall', await user('DOCTOR'))).error, 'PERMISSION_DENIED');
  const results = await Promise.all([1, 2, 3].map(() => call('completeCall', doctor)));
  assert.equal(results.filter((r) => r.entryId).length, 1);
  assert.equal((await call('completeCall', doctor)).error, 'FAILED_PRECONDITION');
  assert.equal((await video(a, entryId)).error, 'FAILED_PRECONDITION');
  assert.equal((await video(doctor, entryId)).error, 'FAILED_PRECONDITION');
  await mediaStatusIs(entryId, 'CLOSED');

  const saved = await consultation(entryId);
  assert.ok(saved.mediaClosedAt && saved.endAt > saved.startAt && saved.durationMinutes > 0);
  // The token has minutes left, but LiveKit no longer has the room.
  assert.ok(claims(token).exp > Date.now() / 1000);
  assert.equal(await livekitAnswer(token), 404);
  assert.equal((await queueState()).prediction.completedCallCount, 1);
  assert.equal((await eventTypes()).filter((type) => type === 'CALL_END').length, 1);
  await assertQueue([b]);
});

test('VID-T12 approving B leaves the active call and its room alone', async () => {
  const { a, b, doctor, entryId } = await startCall();
  const { token } = await video(a, entryId);
  const [c] = await patients(1);
  await joinInOrder([c]);
  const { requestId } = await call('requestPriority', c);
  await call('reviewPriority', doctor, { requestId, decision: 'APPROVED' });
  assert.equal((await queueState()).activeEntryId, entryId);
  assert.equal((await consultation(entryId)).mediaStatus, 'ACTIVE');
  assert.equal(await livekitAnswer(token), 200);
  await assertQueue([c, b]);
});

test('VID-T15 LiveKit rejects a changed token', async () => {
  const { a, entryId } = await startCall();
  const { token } = await video(a, entryId);
  const [head, body, signature] = token.split('.');
  const changed = Buffer.from(JSON.stringify({ ...claims(token), sub: 'intruder' })).toString('base64url');
  assert.equal(await livekitAnswer(`${head}.${changed}.${signature}`), 401);
  assert.equal(await livekitAnswer(`${head}.${body}.`), 401);
  assert.equal((await entryOf(a)).state, 'IN_CALL');
});

test('VID-T17 approval and callNext at once start one valid call', async () => {
  const people = await patients(3);
  const doctor = await user('DOCTOR');
  await joinInOrder(people);
  const { requestId } = await call('requestPriority', people[2]);
  const [approved, ...calls] = await Promise.all([
    call('reviewPriority', doctor, { requestId, decision: 'APPROVED' }),
    call('callNext', doctor),
    call('callNext', doctor),
  ]);
  assert.equal(calls.filter((r) => r.entryId).length, 1);
  assert.equal(approved.status, 'APPROVED', JSON.stringify(approved));
  assert.equal((await list('queueEntries')).filter((e) => e.state === 'IN_CALL').length, 1);
  assert.ok((await video(doctor, calls.find((r) => r.entryId).entryId)).token);
});

test('VID-T18 signed-out and malformed requests are refused', async () => {
  const { a, entryId } = await startCall();
  assert.equal((await video(null, entryId)).error, 'UNAUTHENTICATED');
  for (const bad of [undefined, '', 'a/b', 7, { id: entryId }, 'x'.repeat(129)]) {
    assert.equal((await video(a, bad)).error, 'INVALID_ARGUMENT');
  }
  assert.equal((await video(a, 'unknown')).error, 'PERMISSION_DENIED');
});

test('VID-T19 clients cannot write consultations; patients cannot read them', async () => {
  const { a, b, doctor, entryId } = await startCall();
  for (const who of [a, b, doctor]) {
    for (const field of ['roomName', 'mediaStatus', 'endAt']) {
      const { status } = await send('PATCH', `${DOCS}/consultations/${entryId}?updateMask.fieldPaths=${field}`, {
        token: who.token, body: { fields: { [field]: { stringValue: 'x' } } },
      });
      assert.equal(status, 403);
    }
  }
  assert.equal((await send('GET', `${DOCS}/consultations/${entryId}`, { token: a.token })).status, 403);
});

test('the call time cannot start before both people are connected', async () => {
  const { a, b, doctor, entryId } = await startCall();
  const mark = (who) => call('markConnected', who, { entryId });
  assert.equal((await mark(b)).error, 'PERMISSION_DENIED');
  assert.equal((await mark(null)).error, 'UNAUTHENTICATED');
  assert.ok((await mark(doctor)).error); // no room yet
  await video(doctor, entryId);
  await video(a, entryId);
  assert.equal((await mark(a)).error, 'FAILED_PRECONDITION'); // allowed in, but not there
  assert.equal((await entryOf(a)).callConnectedAt, null);
  await call('completeCall', doctor);
  assert.equal((await mark(a)).error, 'FAILED_PRECONDITION');
  assert.equal((await entryOf(a)).callConnectedAt, null);
});

test('VID-X1 a call from before Step 05 has no room, but can still be completed', async () => {
  const { a, doctor, entryId } = await startCall();
  await send('PATCH', `${DOCS}/consultations/${entryId}?updateMask.fieldPaths=roomName&updateMask.fieldPaths=mediaStatus`, {
    token: 'owner', body: { fields: {} },
  });
  assert.equal((await video(a, entryId)).error, 'FAILED_PRECONDITION');
  assert.equal((await call('completeCall', doctor)).entryId, entryId);
  await mediaStatusIs(entryId, 'CLOSED');
});

test('VID-X2 LiveKit going down affects video only, and cleanup can be retried', async (t) => {
  if (!ownServer) return t.skip('another LiveKit server is in use');
  const { a, b, doctor, entryId } = await startCall();
  await stopLivekit();
  assert.equal((await video(a, entryId)).error, 'UNAVAILABLE');
  assert.equal((await entryOf(a)).state, 'IN_CALL');

  assert.equal((await call('completeCall', doctor)).entryId, entryId);
  await sleep(3000);
  assert.equal((await consultation(entryId)).mediaStatus, 'ENDING');
  assert.equal((await entryOf(a)).state, 'COMPLETED');
  const { prediction } = await queueState();

  await startLivekit();
  // The emulator does not repeat failed triggers as Firebase does, so touch
  // the document to run the cleanup again.
  await send('PATCH', `${DOCS}/consultations/${entryId}?updateMask.fieldPaths=retry`, {
    token: 'owner', body: { fields: { retry: { booleanValue: true } } },
  });
  await mediaStatusIs(entryId, 'CLOSED');
  assert.deepEqual((await queueState()).prediction, prediction);
  assertNear(prediction.completedCallCount, 1, 0);
  assert.equal((await eventTypes()).filter((type) => type === 'CALL_END').length, 1);
  await assertQueue([b]);
});
