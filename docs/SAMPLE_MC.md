# Sample MC: what was built and tested

23 December 2026. The requirements are in `MC_FEATURE_IMPLEMENTATION.md` and
`MC_FEATURE_REPORT_CHANGELOG.md` (FYP2-CR-001). **Supervisor approval for this
feature has not been confirmed**, so the report must not claim it.

The certificate is a simulation with fictional text. Every page and certificate
screen says `SAMPLE — NOT VALID FOR OFFICIAL USE`.

## Flow

1. Doctor: the completion page, or a row in History, opens **Issue Sample MC**.
   The form takes a demo reason (5 to 200 characters) and sample leave dates.
2. The server checks the role, the consultation, the reason and the dates, makes
   the PDF, and saves it with its record and an audit event in one transaction.
3. Patient: Home, **My Sample Certificates**, then View PDF or Download PDF.

It never calls `completeCall`, and leaves the queue, consultation and EMA alone.

## Differences from the plan

| Plan | Built | Why |
|---|---|---|
| PDF in Firebase Storage | PDF (about 2 KB) in the server-only Firestore collection `simulatedMedicalCertificateFiles` | Same privacy without another service. The record, file and event are saved together or not at all. `storagePath` holds the Firestore path. |
| Short-lived download link | `getSampleMcDownload` returns the PDF to its signed-in patient | The plan allows an authenticated stream. No link exists to share or expire. |
| `listMySampleMcs` function | A live Firestore query, limited by the rules to the patient's own records | How the rest of the app reads data. |
| Certificate details page | The buttons are on the list | One step fewer. |

Reasons accept English letters, numbers and punctuation only, because the PDF's
built-in font has no others.

Still to decide: how long to keep the reasons and PDFs. Nothing deletes them
now, except that local emulator data is cleared when the emulators stop.

## Test results, 23 December 2026

Server: `functions/test/sampleMc.test.mjs`, on the Firebase emulators. App:
`test/widget_test.dart`, with stand-in services. **Not yet run on a phone or
simulator**, so opening and saving the PDF there is not confirmed. The iOS and
Android debug builds succeed.

| Test | Result | Checked by |
|---|---|---|
| MC-T01 form for a completed consultation | Pass | Server and app |
| MC-T02 WAITING or IN_CALL refused | Pass | Server; the app offers no button |
| MC-T03 patient cannot issue | Pass | Server |
| MC-T04 empty reason | Pass | Server and app |
| MC-T05 reason too long | Pass | Server refuses 201; the app stops at 200 |
| MC-T06 PDF issued and labelled | Pass | Server, and the PDF was inspected |
| MC-T07 patient gets their own PDF | Pass, except on a device | Server and app |
| MC-T08 another patient's PDF refused | Pass | Server and rules |
| MC-T09 anonymous access refused | Pass | Server and rules; there is no public URL |
| MC-T10 repeated or simultaneous issue | Pass | Server: one record, one event |
| MC-T11 no second CALL_END, EMA unchanged | Pass | Server |
| MC-T12 records cannot be changed from the app | Pass | Rules |
| MC-T13 failure shown, retry works | Pass | App, with a simulated failure |
| MC-T14 Coming Soon doctors do nothing | Pass | App (P02A-T01 to T03) |

Example: `test_evidence/sample_mc_example.pdf`.
