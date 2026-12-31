import assert from 'node:assert/strict';

const project = process.env.GCLOUD_PROJECT ?? '';
if (!project.startsWith('demo-')) {
  throw new Error('These tests erase data. Run them with --project demo-telequeue.');
}
const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099'}`;
const STORE = `http://${process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080'}`;
export const DOCS = `${STORE}/v1/projects/${project}/databases/(default)/documents`;
const FUNCTIONS = `http://127.0.0.1:${process.env.FUNCTIONS_PORT ?? 5001}/${project}/asia-southeast1`;

export async function send(method, url, { token, body } = {}) {
  const response = await fetch(url, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(token && { authorization: `Bearer ${token}` }),
    },
    body: body && JSON.stringify(body),
  });
  const text = await response.text();
  return { status: response.status, body: text ? JSON.parse(text) : null };
}

const decode = (value) => {
  if ('integerValue' in value) return Number(value.integerValue);
  if ('nullValue' in value) return null;
  if ('arrayValue' in value) return (value.arrayValue.values ?? []).map(decode);
  if ('mapValue' in value) return decodeFields(value.mapValue.fields);
  return Object.values(value)[0];
};
const decodeFields = (fields = {}) =>
  Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, decode(value)]));
const decodeDoc = (doc) => ({ id: doc.name.split('/').pop(), ...decodeFields(doc.fields) });

export async function list(collection) {
  const result = await send('GET', `${DOCS}/${collection}?pageSize=300`, { token: 'owner' });
  return (result.body.documents ?? []).map(decodeDoc);
}
export const waiting = async () =>
  (await list('queueEntries'))
    .filter((entry) => entry.state === 'WAITING')
    .sort((a, b) => a.position - b.position);

let count = 0;
export async function user(role, displayName = role) {
  const { body } = await send(
    'POST',
    `${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=local`,
    { body: { email: `u${process.pid}.${++count}@example.test`, password: 'local-emulator-only', returnSecureToken: true } },
  );
  if (role) {
    await send('PATCH', `${DOCS}/users/${body.localId}`, {
      token: 'owner',
      body: { fields: { role: { stringValue: role }, displayName: { stringValue: displayName } } },
    });
  }
  return { uid: body.localId, token: body.idToken };
}

export async function call(name, who, data = {}) {
  const { body } = await send('POST', `${FUNCTIONS}/${name}`, { token: who?.token, body: { data } });
  return body.error ? { error: body.error.status } : body.result;
}

export async function queueState() {
  return (await list('systemState'))[0];
}

export const assertNear = (actual, expected, tolerance = 0.001) =>
  assert.ok(Math.abs(actual - expected) <= tolerance, `${actual} is not near ${expected}`);

/**
 * Checks the stored list, positions and both estimates all agree, working the
 * estimates out again from the stored model and call start.
 */
export async function assertQueue(people) {
  const queue = await waiting();
  assert.deepEqual(queue.map((e) => e.patientId), people.map((p) => p.uid));
  assert.deepEqual(queue.map((e) => e.position), people.map((_, i) => i + 1));
  const state = await queueState();
  assert.deepEqual(state.waitingEntryIds, queue.map((e) => e.id));
  const active = (await list('consultations')).find((c) => c.id === state.activeEntryId);
  const { baselineMeanMin, emaMeanMin } = state.prediction ?? { baselineMeanMin: 10, emaMeanMin: 10 };
  queue.forEach((entry, ahead) => {
    const elapsed = active && (Date.parse(entry.etaCalculatedAt) - Date.parse(active.startAt)) / 60_000;
    const expected = (mean) => (active ? Math.max(0, mean - elapsed) : 0) + ahead * mean;
    assertNear(entry.etaFixedMinutes, expected(baselineMeanMin));
    assertNear(entry.etaEmaMinutes, expected(emaMeanMin));
    assert.equal(entry.etaMinutes, entry.etaEmaMinutes);
  });
  // The count patients see is the same queue, once anything has happened.
  const [summary] = await list('queueSummary');
  if (summary) assert.equal(summary.waitingCount, queue.length);
  // All estimates come from the same event, so they are comparable.
  assert.ok(new Set(queue.map((e) => e.etaCalculatedForEventSequence)).size <= 1);
}

const ACTOR_ROLES = {
  JOIN: ['PATIENT'], CANCEL: ['PATIENT'], PRIORITY_REQUEST: ['PATIENT'],
  CALL_START: ['DOCTOR'], CALL_END: ['DOCTOR', 'PATIENT'],
  PRIORITY_APPROVE: ['DOCTOR'], PRIORITY_REJECT: ['DOCTOR'],
  DOCTOR_ONLINE: ['DOCTOR'], DOCTOR_OFFLINE: ['DOCTOR', 'SYSTEM'],
  SAMPLE_MC_ISSUE: ['DOCTOR'], SAMPLE_MC_DOWNLOAD: ['PATIENT'],
};

/** The audit event types in order. Also checks that each names a possible role. */
export async function eventTypes() {
  const events = (await list('auditEvents')).sort((a, b) => a.eventSequence - b.eventSequence);
  for (const { eventType, actorRole } of events) {
    assert.ok(ACTOR_ROLES[eventType].includes(actorRole), `${eventType} by ${actorRole}`);
  }
  return events.map((e) => e.eventType);
}

export const patients = (n) => Promise.all(Array.from({ length: n }, () => user('PATIENT')));

export async function joinInOrder(people) {
  for (const person of people) {
    const result = await call('joinQueue', person);
    assert.ok(result.entryId, JSON.stringify(result));
  }
}

/** Empties Firestore and creates the starting queue state. */
export async function resetQueue() {
  await send('DELETE', `${STORE}/emulator/v1/projects/${project}/databases/(default)/documents`);
  await send('PATCH', `${DOCS}/systemState/mainDoctor`, {
    token: 'owner',
    body: {
      fields: {
        nextArrivalSequence: { integerValue: '0' },
        nextEventSequence: { integerValue: '0' },
        nextApprovalSequence: { integerValue: '0' },
        waitingEntryIds: { arrayValue: {} },
        activeEntryId: { nullValue: null },
        prediction: {
          mapValue: {
            fields: {
              baselineMeanMin: { integerValue: '10' },
              emaMeanMin: { integerValue: '10' },
              alpha: { doubleValue: 0.1 }, // tuned in Step 06
              completedCallCount: { integerValue: '0' },
              lastUpdatedEventSequence: { nullValue: null },
              modelVersion: { stringValue: 'fixed-v1-ema-v1' },
            },
          },
        },
      },
    },
  });
}
