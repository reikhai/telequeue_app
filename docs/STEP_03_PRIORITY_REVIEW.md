# TeleQueue Step 03: implementation record

Implements `TeleQueue_FYP2_Step_03_Priority_Review.md` v1.0.
**Status, 22 December 2026:** built and tested on local Firebase emulators and the iPhone 18 Pro simulator (iOS 27.0). **Not tested on Android. Not deployed** to the live project.

Priority Review is a manual, simulated doctor decision. It does not clinically prioritise patients. The estimated wait is still the Step 02 placeholder, so it shows 0 minutes for the first patient even during a call. Step 04 addresses this.

## How it works

- A waiting patient can ask once per queue entry. No reason or medical detail is requested or stored. The order, position and estimate do not change.
- The doctor approves or rejects. Approval moves the patient behind earlier approvals and ahead of everyone else. Rejection changes nothing in the queue.
- An active call is never interrupted.
- Each change and its audit event are saved in the same transaction.
- Since 30 December 2026, every audit event also has `actorRole`: `PATIENT`, `DOCTOR`, or `SYSTEM` for the automatic offline. An approval or rejection therefore names the reviewer and their role (NFR07). It is the role the server checked for that action, never one the app sent. Older events do not have it. Tests: AR-T01 and T02 (`functions/test/priority.test.mjs`).

## Differences from the guide's sample code

| Guide | Built | Reason |
| --- | --- | --- |
| Section 8 audit migration | Already done in Step 02 | All seven event types share `nextEventSequence`, so numbers are unique and in order |
| Doctor's list not mentioned | Sorted by `position`, not `arrivalSequence` | Otherwise approved patients would appear in their old place. The index changed to match |
| Rejection rewrites the queue in arrival order | Rejection leaves the queue untouched | Same result, and matches the section 3 contract |
| Migration script (section 4.3) | Not needed | No live queue data exists. Missing fields are treated as normal (test PR-X4) |

If a patient leaves or is called before a decision, the request stays `PENDING` in the database, because the guide defines no other status. The server refuses to decide it and the doctor's screen hides it.

Emergency Help stays fixed at the bottom of the patient's queue screen. The FYP 1 survey found only 46.7% understood it (Q15), so the page says directly what it does not do. The new wording has not been tested with users.

## Test results

| Test | Result | Tested by |
| --- | --- | --- |
| PR-T01 Request is pending, order and ETA unchanged | Pass | Backend, app, iOS |
| PR-T02 Patient cannot decide | Pass | Backend |
| PR-T03 Approval moves B ahead of A | Pass | Backend, iOS |
| PR-T04 Rejection keeps the normal place | Pass | Backend, iOS |
| PR-T05 Approval does not interrupt a call | Pass | Backend, iOS |
| PR-T06 Earlier approval comes first | Pass | Backend |
| PR-T07 Approved patient cancels | Pass | Backend |
| PR-T08 Duplicate decisions: one decision, one event | Pass | Backend |
| PR-T09 Emergency Help is guidance only | Pass | App, iOS |
| PR-T10 EMA vs fixed replay | Deferred to Step 06 | - |

The guide's extra security and concurrency checks also pass (PR-T06b and PR-X1 to PR-X5).

- Backend: 29 of 29 pass, 14 for Step 03 and 15 for Step 02.
- App: 22 of 22 pass.
- iOS: the Step 03 flow passes, and the Step 02 flow still passes.

Evidence in `test_evidence/step03`: `backend_results.txt`, `audit_excerpt.txt` and nine screenshots in `ios`.

## Run it

Same as Step 02 (`docs/STEP_02_QUEUE.md`). Device tests, with the emulators running:
`flutter test integration_test/all_test.dart -d <device> --dart-define=USE_EMULATORS=true`

## Before going live

As in Step 02, and also set `nextApprovalSequence: 0` when creating `systemState/mainDoctor`.
