# TeleQueue mobile UI: implementation record

Implements `TeleQueue_FYP2_Mobile_UI_Design_Specification.md` v1.0 and the Patient / Doctor App Flow image, 22 December 2026.
The redesign changed only the app. Later, the server also began saving the queue's totals for the doctor list (see Specification v1.2 below).

## Where things are

| Screens | Code |
| --- | --- |
| Theme, cards, chips, banners, dialogs, Profile tab | `lib/core/` |
| App and role routing | `lib/app/` |
| Login | `lib/features/auth/` |
| Patient Home, Queue, Priority Review, Emergency Help | `lib/features/patient/` |
| Doctor Home, Queue, Reviews, History, Complete Consultation | `lib/features/doctor/` |
| Video | `lib/features/consultation/` |
| Analytics | `lib/features/evaluation/` |

Patient tabs: Home, Queue, Profile. Doctor tabs: Home, Queue, History, Profile.

Analytics shows the saved Step 06 figures. `node tools/build_evaluation_asset.mjs` copies them from `evaluation/output` into `assets/evaluation_results.json`. Run it again if the evaluation is ever rerun. The chart is session 1 of each scenario, chosen by order and not by result.

History lists the latest 50 completed calls: alias, end time and length. The doctor could already read these entries under the existing rules.

## Differences from the image

| Image | Built | Reason |
| --- | --- | --- |
| Symptoms, consultation type, free-text reason | Not built | Specification section 11: no clinical information |
| Doctor's notes | Not built | Same |
| My Appointments, patient History | Emergency Help and My Profile | Appointments are out of scope; FR15 needs Emergency Help; patients cannot list past entries |
| Create Account | Not built | Accounts are provisioned by the administrator |
| MAE 4.28, MBE -0.67 | The real Step 06 figures | The image's numbers are only illustrative |
| Doctor's red video button | Leaves the video only | Complete Consultation is a separate step that ends the call |

## Differences from the specification

| Specification | Built | Reason |
| --- | --- | --- |
| Reason choices on a review request (optional) | Not built | The server stores no reason, by design since Step 03 |
| Synthetic Audit tile | Consultation History | `auditEvents` is closed to every app user by the security rules |
| Help and Reviews tabs | Opened from Home, and Help from Queue too | Follows the image's navigation |
| Approved and Rejected reviews | Only patients waiting now | Past patients cannot be decided on |
| "of N waiting patients" for the patient | Not shown | Patients cannot read the rest of the queue |
| Text size and notification settings (optional) | Not built | The app follows the phone's text size, and sends no notifications |

Completing a consultation and approving or rejecting a request ask for confirmation.

## Simplified, 22 December 2026

- Every button, tile, field and card uses one corner radius: `cornerRadius` (12) in `lib/core/theme/app_theme.dart`. Status labels are not buttons, and stay rounded.
- A shortcut that repeated a tab is gone: My Profile and Consultation History on Home, and the Completed list inside Queue Management.
- The connection label shows only while reconnecting.
- The doctor's queue shows the EMA estimate. The fixed estimate and model values are under Prediction details.
- Analytics keeps the scenario, method, MAE, MBE and chart in view. The comparison and table are under Details.
- Kept because the specification asks for them: the academic notice on Login, the no-treatment notice before joining, "May change" and "Last updated" on the estimate, and the reconnecting warning.

These replace the image and the tables above where they differ.

## Specification v1.2: one doctor, others Coming Soon, 22 December 2026

The project has **one simulated doctor and one queue**. Patients go Home → General Practitioner → doctor list → Doctor Details → Join Queue → My Queue. Priority Review is requested from My Queue only.

- **Dr. A — Demo Doctor** is the only card that works. It shows the real waiting count and the estimate for someone who would join now.
- **Dr. B and Dr. C** are placeholders with a disabled Coming Soon button. They cannot be tapped, also with a screen reader, and have no count, estimate or data. Their names are in `doctor_listing_screen.dart`.
- Several doctors with separate queues are future work only. The report section is `docs/FYP2_Report_Future_Improvement.docx`.

### The waiting count and estimate

Patients cannot read the queue, so the server now saves its totals in `queueSummary/mainDoctor`: `waitingCount`, `estimatedWaitForNewArrival` and `updatedAt`. It does this in the same transaction as each queue change. Every signed-in user can read it, nobody can write it, and it holds nothing about any patient.

This is the only backend addition. The functions' names and inputs, the queue order, Priority Review, the EMA model and the Step 06 evaluation are unchanged.

- The count leaves out the patient in a call. The estimate includes the time left in that call.
- An estimate that is offline or unknown reads "Estimate unavailable". It is unknown when the active call has run past its average and nobody is waiting.
- The totals first appear after the first queue change. The seed script also creates them.

| v1.2 | Built | Reason |
| --- | --- | --- |
| Doctor availability | Not shown for Dr. A | The backend does not record it |
| "View Queue / Join Queue" button on the card | The whole card opens Doctor Details | One way to open it |
| Separate P03 Join Queue screen | Joined from Doctor Details | It would repeat the same doctor and button |
| "—" for count and estimate on placeholders | Left out | Coming Soon already says it, with less on the screen |

## Test results, 22 December 2026

- App: 40 of 40 pass, including the disabled placeholders, equal button corners, contrast, labels, touch size, a small phone with double-size text, and landscape.
- Server: 59 of 59 pass, one of them new for the totals. The LiveKit outage test ran with its own LiveKit server.
- Step 06 replay: 16 of 16 pass, and the saved results reproduce exactly.
- iPhone 17e simulator, against local emulators: queue, priority, waiting-time and video flows pass.
- Not tested: Android with this design, and Switch Camera, which needs a real camera. `integration_test/camera_test.dart` is updated for the new controls but has not been run.

Evidence in `test_evidence/ui`: `results.txt`, `ios_backend` (real backend) and `ios_screens` (every screen, with stand-in data).
