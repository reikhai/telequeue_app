# TeleQueue Step 02: implementation record

Implements `TeleQueue_FYP2_Step_02_FIFO_Queue_Management.md` v1.0.
**Status, 22 December 2026:** built and tested on local Firebase emulators. **Not deployed** to the live project.

The estimated wait is a placeholder (patients ahead x 10 minutes). It is not a validated prediction and ignores time left in an active call. Step 04 replaced it: see `STEP_04_WAITING_TIME.md`.

## Differences from the guide's sample code

| Guide | Built | Reason |
| --- | --- | --- |
| `eventSequence` reuses the arrival counter | Separate `nextEventSequence` counter in `systemState/mainDoctor` | Guide note 5: the sample's numbers repeat. Each event now has a unique, ordered number |
| Random audit event IDs | The event number is the ID | An event cannot be overwritten or duplicated |
| Default region | `asia-southeast1` in the functions and the app | Guide note 7; matches the database |
| No index file | `firestore.indexes.json` | The doctor's list filters by `state` and sorts by `arrivalSequence` (by `position` since Step 03), which needs an index on the live project. The emulator does not check this |

Still open, from guide note 6: request IDs for safe retries are not added. A repeated request is rejected and does not change the queue twice.

## Test results

| Test | Result | Tested by |
| --- | --- | --- |
| S02-T01 Patient A joins at position 1 | Pass | Backend |
| S02-T02 Repeated join, including 4 at once | Pass | Backend |
| S02-T03 Order A, B, C; also 8 simultaneous joins | Pass | Backend |
| S02-T04 B cancels, C moves up | Pass | Backend, devices |
| S02-T05 Cannot cancel another patient's entry | Pass | Backend |
| S02-T06 Patient denied `callNext`, and `completeCall` for a call they are not in | Pass | Backend |
| S02-T07 First WAITING becomes IN_CALL | Pass | Backend, devices |
| S02-T08 Second call rejected while active | Pass | Backend |
| S02-T09 Completed with times and duration | Pass | Backend, devices |
| S02-T10 Direct client writes denied | Pass | Backend |
| S02-T11 4 simultaneous `callNext`: one call starts | Pass | Backend |
| S02-T12 Lost connection shown, then recovers | Pass | App tests, devices |
| S02-T13 Repeated cancellation changes nothing more | Pass | Backend |

- Backend: 15 of 15 pass (`functions/test/queue.test.mjs`), including two extra tests: mixed simultaneous actions, and a full queue or missing state document. Output: `test_evidence/step02/backend_results.txt`.
- App: 15 of 15 pass (`test/widget_test.dart`).
- Devices: the full flow (`integration_test/queue_test.dart`) passes on the Android emulator (API 36) and the iPhone 18 Pro simulator (iOS 27.0). Screenshots: `test_evidence/step02/android` and `ios`.
- The first Android run passed but was slow (3 min 39 s). A repeat took 1 min 3 s. The screenshots are from the repeat.

## Run it locally

1. `tools/start_emulators.sh`, and leave it running.
2. In a second terminal: `node tools/seed_emulator.mjs`. This creates the synthetic accounts and `systemState/mainDoctor`.
3. `flutter run -d <device> --dart-define=USE_EMULATORS=true`

Data can be viewed at http://127.0.0.1:4000/. It is cleared when the emulators stop.

Backend tests, for all steps (needs Java 25+): `tools/test_backend.sh`

## Before going live

1. Upgrade the Firebase project to the Blaze plan.
2. Create `systemState/mainDoctor` once in Firebase Console, with the guide's initial values plus `nextEventSequence: 0`.
3. Deploy the functions, `firestore.rules` and `firestore.indexes.json`.
