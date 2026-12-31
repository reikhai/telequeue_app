# TeleQueue: doctor online/offline status

Added 30 December 2026. Covers "Set simulated online/offline status" in the FYP 1 proposal, section 5.2. **Not deployed** to the live project.

## How it works

The doctor taps the **Online** or **Offline** label on Home and confirms on a sheet from the bottom.

| While offline | |
| --- | --- |
| New patients | Cannot join. The doctor list and Doctor Details say so |
| Waiting patients | Keep their place and can still cancel. The estimate reads "Paused" |
| Doctor | Cannot call the next patient. Can still decide Priority Review requests |

- The server checks these rules, not only the buttons.
- The doctor cannot go offline during a call.
- Going back online makes new estimates from that moment. The EMA never changes.

## Automatic offline

The doctor's app reports to the server every 15 seconds while it is open. With no report for 45 seconds, because the app was closed, left in the background, signed out or has no connection, the doctor becomes offline. Patients see it after about a minute.

- When the app reports again, the doctor is online again by itself. A doctor who chose Offline stays offline.
- A call is never ended this way. If the doctor is still gone when it ends, offline follows.
- The server's clock decides. A patient's app only asks it to check, and joining is refused as soon as the 45 seconds have passed.
- If nobody has the patient app open, the change is recorded when someone next opens it, or not at all if the doctor returns first.

## Data

- `setDoctorOnline({ isOnline })`: a new Cloud Function, for the doctor only.
- `isOnline` in `systemState/mainDoctor` and `queueSummary/mainDoctor`. Missing means online, so existing data needs no change.
- `offlineReason` in `systemState/mainDoctor`: `DOCTOR` or `DISCONNECTED`.
- `doctorHeartbeat` and `checkDoctorPresence`: Cloud Functions. The last report is in `doctorPresence/mainDoctor`, which holds only a time.
- Audit events `DOCTOR_ONLINE` and `DOCTOR_OFFLINE`, with the reason and a null `entryId`. The actor and role of an automatic offline are `SYSTEM`. A repeated request adds none.

The formulas and the Step 06 evaluation are unchanged. Time offline is not part of the waiting-time model or of the evaluation, which is a limitation to state in the report.

## Tests

| Test | Checks |
| --- | --- |
| DS-T01 to DS-T07 (`functions/test/status.test.mjs`) | Joining, calling, cancelling, roles, repeats, simultaneous actions, EMA |
| DS-T13 to DS-T16 (same file) | Automatic offline and return, calls, roles |
| DS-T08 to DS-T11, T17, T18 (`test/widget_test.dart`) | Sheet, errors, patient screens, accessibility, reports |
| DS-T12, T19 (`integration_test/status_test.dart`) | The whole flow on a device |
