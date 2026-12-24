// The simulated medical certificate, MC-T01 to MC-T12. See queue.test.mjs.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { PDFDocument } from 'pdf-lib';

import {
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

beforeEach(resetQueue);

const CERTIFICATES = 'simulatedMedicalCertificates';
const FILES = 'simulatedMedicalCertificateFiles';
const form = (entryId, changes = {}) => ({
  entryId,
  reason: 'FYP demonstration reason',
  leaveStartDate: '2026-12-23',
  leaveEndDate: '2026-12-24',
  ...changes,
});

/** Two patients: the first one's consultation is completed. */
async function completedCall() {
  const doctor = await user('DOCTOR');
  const [a, b] = await patients(2);
  await joinInOrder([a, b]);
  const { entryId } = await call('callNext', doctor);
  assert.ok((await call('completeCall', doctor)).entryId);
  return { doctor, a, b, entryId };
}

const read = async (path, who) =>
  (await send('GET', `${DOCS}/${path}`, { token: who?.token })).status;

const query = async (who, patientId) => {
  const { body } = await send('POST', `${DOCS}:runQuery`, {
    token: who.token,
    body: {
      structuredQuery: {
        from: [{ collectionId: CERTIFICATES }],
        where: patientId && {
          fieldFilter: {
            field: { fieldPath: 'patientId' },
            op: 'EQUAL',
            value: { stringValue: patientId },
          },
        },
      },
    },
  });
  // Refusals come alone, or in a list.
  const [first] = [body].flat();
  return first.error ? first.error.status : body.filter((row) => row.document).length;
};

test('MC-T01/T06 a completed consultation gets one labelled PDF', async () => {
  const { doctor, a, entryId } = await completedCall();
  // Allowed to look before there is one, which is how the form opens.
  assert.equal(await read(`${CERTIFICATES}/${entryId}`, doctor), 404);
  const issued = await call('issueSampleMc', doctor, form(entryId, { reason: '  FYP \n demonstration reason ' }));
  assert.deepEqual(issued, { certificateId: 'MC-DEMO-001', alreadyIssued: false });
  const [certificate] = await list(CERTIFICATES);
  assert.equal(certificate.id, entryId);
  assert.equal(certificate.patientId, a.uid);
  assert.equal(certificate.doctorId, doctor.uid);
  assert.equal(certificate.reason, 'FYP demonstration reason');
  assert.equal(certificate.status, 'ISSUED');
  assert.equal(certificate.isSimulation, true);
  assert.ok(Date.parse(certificate.issuedAt));
  assert.deepEqual((await eventTypes()).slice(-1), ['SAMPLE_MC_ISSUE']);
});

test('MC-T02 WAITING, IN_CALL and unknown entries are refused', async () => {
  const doctor = await user('DOCTOR');
  const [a, b] = await patients(2);
  await joinInOrder([a, b]);
  const [, second] = (await list('queueEntries')).sort((x, y) => x.arrivalSequence - y.arrivalSequence);
  const { entryId } = await call('callNext', doctor);
  for (const id of [second.id, entryId, 'missing']) {
    assert.equal((await call('issueSampleMc', doctor, form(id))).error, 'FAILED_PRECONDITION');
  }
  assert.equal((await list(CERTIFICATES)).length, 0);
  assert.equal((await list(FILES)).length, 0);
});

test('MC-T03 only the doctor of the consultation can issue', async () => {
  const { a, entryId } = await completedCall();
  const other = await user('DOCTOR');
  const noRole = await user(null);
  assert.equal((await call('issueSampleMc', a, form(entryId))).error, 'PERMISSION_DENIED');
  assert.equal((await call('issueSampleMc', other, form(entryId))).error, 'PERMISSION_DENIED');
  assert.equal((await call('issueSampleMc', noRole, form(entryId))).error, 'PERMISSION_DENIED');
  assert.equal((await call('issueSampleMc', null, form(entryId))).error, 'UNAUTHENTICATED');
  assert.equal((await list(CERTIFICATES)).length, 0);
});

test('MC-T04/T05 the server checks the reason and the dates itself', async () => {
  const { doctor, entryId } = await completedCall();
  for (const changes of [
    { reason: undefined },
    { reason: '   \n ' },
    { reason: 'abcd' },
    { reason: 'x'.repeat(201) },
    { reason: 'Contoh 中文 reason' },
    { reason: 12345 },
    { leaveStartDate: '2026-12-25' },
    { leaveStartDate: '2026-02-30' },
    { leaveEndDate: 'tomorrow' },
    { leaveEndDate: undefined },
    { entryId: 'a/b' },
  ]) {
    const result = await call('issueSampleMc', doctor, form(entryId, changes));
    assert.equal(result.error, 'INVALID_ARGUMENT', JSON.stringify(changes));
  }
  assert.equal((await list(CERTIFICATES)).length, 0);
  // The longest reason, without a space, still fits on the page.
  assert.ok((await call('issueSampleMc', doctor, form(entryId, { reason: 'W'.repeat(200) }))).certificateId);
});

test('MC-T07 the patient sees and downloads their own PDF', async () => {
  const { doctor, a, entryId } = await completedCall();
  await call('issueSampleMc', doctor, form(entryId));
  assert.equal(await read(`${CERTIFICATES}/${entryId}`, a), 200);
  assert.equal(await query(a, a.uid), 1);
  const file = await call('getSampleMcDownload', a, { entryId });
  assert.equal(file.fileName, 'SAMPLE-MC-DEMO-001.pdf');
  const pdf = await PDFDocument.load(Buffer.from(file.pdfBase64, 'base64'));
  assert.equal(pdf.getPageCount(), 1);
  assert.match(pdf.getTitle(), /SAMPLE — NOT VALID FOR OFFICIAL USE/);
  assert.deepEqual((await eventTypes()).slice(-1), ['SAMPLE_MC_DOWNLOAD']);
});

test('MC-T08/T09 nobody else gets the PDF, and it cannot be read directly', async () => {
  const { doctor, a, b, entryId } = await completedCall();
  await call('issueSampleMc', doctor, form(entryId));
  const events = await eventTypes();
  assert.equal((await call('getSampleMcDownload', b, { entryId })).error, 'PERMISSION_DENIED');
  assert.equal((await call('getSampleMcDownload', b, { entryId: 'missing' })).error, 'PERMISSION_DENIED');
  assert.equal((await call('getSampleMcDownload', doctor, { entryId })).error, 'PERMISSION_DENIED');
  assert.equal((await call('getSampleMcDownload', null, { entryId })).error, 'UNAUTHENTICATED');
  assert.equal(await read(`${CERTIFICATES}/${entryId}`, b), 403);
  assert.equal(await read(`${CERTIFICATES}/${entryId}`, null), 403);
  assert.equal(await query(b, a.uid), 'PERMISSION_DENIED');
  assert.equal(await query(b), 'PERMISSION_DENIED');
  for (const who of [a, b, doctor, null]) {
    assert.equal(await read(`${FILES}/${entryId}`, who), 403);
  }
  assert.deepEqual(await eventTypes(), events);
});

test('MC-T10 repeated and simultaneous requests create one certificate', async () => {
  const { doctor, entryId } = await completedCall();
  const results = await Promise.all([1, 2, 3, 4].map(() => call('issueSampleMc', doctor, form(entryId))));
  assert.equal(results.filter((r) => r.alreadyIssued === false).length, 1);
  assert.equal(results.filter((r) => r.alreadyIssued === true).length, 3);
  const again = await call('issueSampleMc', doctor, form(entryId, { reason: 'Another reason' }));
  assert.deepEqual(again, { certificateId: 'MC-DEMO-001', alreadyIssued: true });
  const certificates = await list(CERTIFICATES);
  assert.equal(certificates.length, 1);
  assert.equal(certificates[0].reason, 'FYP demonstration reason');
  assert.equal((await eventTypes()).filter((type) => type === 'SAMPLE_MC_ISSUE').length, 1);
});

test('MC-T11 issuing and downloading change no call, queue or estimate', async () => {
  const { doctor, a, entryId } = await completedCall();
  const snapshot = async () => {
    const { nextEventSequence, ...state } = await queueState();
    return {
      state,
      entries: await list('queueEntries'),
      summary: await list('queueSummary'),
      consultation: (({ endAt, durationMinutes }) => ({ endAt, durationMinutes }))((await list('consultations'))[0]),
    };
  };
  const before = await snapshot();
  await call('issueSampleMc', doctor, form(entryId));
  await call('getSampleMcDownload', a, { entryId });
  assert.deepEqual(await snapshot(), before);
  assert.equal((await eventTypes()).filter((type) => type === 'CALL_END').length, 1);
  // The queue goes on, with the next event number.
  assert.ok((await call('callNext', doctor)).entryId);
});

test('MC-T12 nobody can change a certificate from the app', async () => {
  const { doctor, a, entryId } = await completedCall();
  await call('issueSampleMc', doctor, form(entryId));
  const body = { fields: { reason: { stringValue: 'Changed' } } };
  for (const who of [a, doctor]) {
    for (const collection of [CERTIFICATES, FILES]) {
      const url = `${DOCS}/${collection}/${entryId}`;
      assert.equal((await send('PATCH', `${url}?updateMask.fieldPaths=reason`, { token: who.token, body })).status, 403);
      assert.equal((await send('DELETE', url, { token: who.token })).status, 403);
    }
  }
  assert.equal((await list(CERTIFICATES))[0].reason, 'FYP demonstration reason');
});
