# TeleQueue Step 04: implementation record

Implements `TeleQueue_FYP2_Step_04_Waiting_Time_Prediction.md` v1.0.
**Status, 22 December 2026:** built and tested on local Firebase emulators and the iPhone 18 Pro simulator (iOS 27.0). **Not tested on Android. Not deployed** to the live project.

This step builds the two estimators. It does **not** show which one is more accurate: see `docs/STEP_06_EVALUATION.md` for that.

## The model

Wait = time left in the active call + patients ahead x average duration.

| | Fixed | EMA |
| --- | --- | --- |
| Average duration | Always the baseline (`m0`) | Starts at `m0`, then `alpha x latest call + (1 - alpha) x old average` |
| Changes when | Never | A call is completed, once per call |
| Shown to | Doctor (test view) | Patients and the doctor |

Current settings: `m0` = 10 minutes, `alpha` = 0.1, version `fixed-v1-ema-v1`. `alpha` was tuned in Step 06 (`docs/STEP_06_EVALUATION.md`) and replaced the guide's example of 0.3 on 22 December 2026. `m0` is still the guide's example value.

Both estimates are calculated on the server in the same transaction as the queue change, from the same order and the same moment.

## Code

- `functions/src/prediction.ts`: the formulas, with no database access.
- `functions/src/evaluationMetrics.ts`: prediction snapshot format, matching to actual waits, MAE and MBE, ready for Step 06.
- `functions/src/index.ts`: every queue change now saves both estimates; `completeCall` updates the EMA.

## Choices to know about

- **When estimates refresh.** They are recalculated on JOIN, CANCEL, CALL_START, CALL_END and PRIORITY_APPROVE. Requesting or rejecting a review leaves them as they are, so neither appears to change a patient's wait. Between events the estimate does not count down; the patient sees "Last updated" with the time. The guide allows this (section 7.4).
- **`demonstrationMeanMin` is replaced** by `prediction.baselineMeanMin`. A state document from an earlier step is upgraded when its first call is completed (test ETA-X1).
- **`etaMinutes` is kept** and equals `etaEmaMinutes`.
- **CALL_END audit events** also record the duration and the new EMA.
- Estimates are stored exactly and rounded up to whole minutes on screen.

## Limitations

- Once a call runs longer than the average, its remaining time is taken as zero, so the first patient sees 0 min although they are still waiting (test ETA-12). This comes from the FYP 1 model.
- Durations use the real clock. Demo calls that last seconds pull the EMA down quickly: from 10 to about 9 minutes after one, and further with each more. Step 06 uses simulated time instead.

## Test results

| Test | Result | Tested by |
| --- | --- | --- |
| ETA-01 Idle doctor: 0, 10, 20 min | Pass | Unit, backend, iOS |
| ETA-02 4 min into a call: about 6 min | Pass | Unit, backend, iOS |
| ETA-03 20-minute call: EMA 10 to 13 at alpha 0.3, or 11 at 0.1 | Pass | Unit (0.3, exact); backend and iOS (0.1) |
| ETA-04 Join or cancel: EMA unchanged | Pass | Backend |
| ETA-05 Pending: order, waits and EMA unchanged | Pass | Backend, iOS |
| ETA-06 Approval recalculates both estimates | Pass | Backend, iOS |
| ETA-07 Approval does not interrupt a call | Pass | Backend |
| ETA-08 Rejection keeps the order, EMA unchanged | Pass | Backend |
| ETA-09 Repeated completion: one EMA update, one event | Pass | Backend |
| ETA-10 Clients cannot write estimates or the model | Pass | Backend |
| ETA-11 Simultaneous actions stay consistent | Pass | Backend |
| ETA-12 Overrunning call adds zero | Pass | Unit, backend |
| ETA-13 Error -2, MAE 2, MBE -2 | Pass | Unit |
| ETA-14 Cancelled patients are not scored | Pass | Unit |
| ETA-15 Same order and checkpoints for both methods | Pass | Unit, on a small made-up log |
| ETA-16 Offline estimate is marked | Pass | App, iOS |

- Backend: 46 of 46 pass (8 unit, 9 estimate, 14 Step 03, 15 Step 02). The Step 02 and 03 tests now also check both estimates after each queue change.
- App: 25 of 25 pass.
- iOS: the Step 02, 03 and 04 flows pass.

In the backend and iOS tests, long calls are simulated by moving the call's start time back in the local database.

Evidence in `test_evidence/step04`: `backend_results.txt`, `audit_excerpt.txt` and seven screenshots in `ios`.

## Run the tests

- Backend: `tools/test_backend.sh`
- App: `flutter test test`
- Device, with `tools/start_emulators.sh` running: `flutter test integration_test/all_test.dart -d <device> --dart-define=USE_EMULATORS=true`

## Before going live

As in Steps 02 and 03, and create `systemState/mainDoctor` with the `prediction` fields shown in `tools/seed_emulator.mjs`.

**Note:** the files in `test_evidence/step04` were made with alpha 0.3. Screenshots with the current 0.1 are in `test_evidence/step06/ios_alpha_0.1`.
