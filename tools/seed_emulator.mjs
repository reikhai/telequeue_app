// Creates synthetic accounts and the queue state document in the LOCAL emulators (localhost only).
// Usage, while the emulators are running: node tools/seed_emulator.mjs
const project = 'telequeue-644f8';
const password = 'local-emulator-only'; // only valid on this machine's emulator
const accounts = [
  ['patient.a@example.test', 'PATIENT', 'Patient A'],
  ['patient.b@example.test', 'PATIENT', 'Patient B'],
  ['patient.c@example.test', 'PATIENT', 'Patient C'],
  ['doctor@example.test', 'DOCTOR', 'Simulated Doctor'],
];

async function send(method, url, body, attempt = 1) {
  const response = await fetch(url, {
    method,
    headers: { 'content-type': 'application/json', authorization: 'Bearer owner' },
    body: JSON.stringify(body),
  });
  const result = { ok: response.ok, body: await response.json() };
  // The Firestore emulator sometimes answers the first writes after an app
  // closes with CANCELLED. Repeating them is safe.
  if (result.body.error?.status === 'CANCELLED' && attempt < 5) {
    await new Promise((resolve) => setTimeout(resolve, 500));
    return send(method, url, body, attempt + 1);
  }
  return result;
}

const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts';
for (const [email, role, displayName] of accounts) {
  let user = await send('POST', `${auth}:signUp?key=local`, { email, password });
  const isNew = user.ok;
  // Device tests clear the profiles but not the accounts, so put the profile
  // of an existing account back too.
  if (!isNew) {
    user = await send('POST', `${auth}:signInWithPassword?key=local`, { email, password });
  }
  if (!user.ok) throw new Error(`${email}: ${user.body.error.message}`);
  const profile = await send(
    'PATCH',
    `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents/users/${user.body.localId}`,
    { fields: { role: { stringValue: role }, displayName: { stringValue: displayName } } },
  );
  if (!profile.ok) throw new Error(JSON.stringify(profile.body));
  console.log(`${email}: ${isNew ? 'created' : 'profile restored'} (${role})`);
}

// Never overwrite: that would reset a queue that is already in use.
const state = await send(
  'POST',
  `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents/systemState?documentId=mainDoctor`,
  {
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
);
console.log(`systemState/mainDoctor: ${state.ok ? 'created' : state.body.error.status}`);

// The totals patients see. The server replaces them at every queue change.
if (state.ok) {
  const summary = await send(
    'PATCH',
    `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents/queueSummary/mainDoctor`,
    { fields: { waitingCount: { integerValue: '0' }, estimatedWaitForNewArrival: { integerValue: '0' } } },
  );
  if (!summary.ok) throw new Error(JSON.stringify(summary.body));
  console.log('queueSummary/mainDoctor: created');
}
