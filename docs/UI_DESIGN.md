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

## Differences from the specification

| Specification | Built | Reason |
| --- | --- | --- |
| Reason choices on a review request (optional) | Not built | The server stores no reason, by design since Step 03 |
| Synthetic Audit tile | Consultation History | `auditEvents` is closed to every app user by the security rules |
| Help and Reviews tabs | Opened from Home, and Help from Queue too | Follows the image's navigation |
| Approved and Rejected reviews | Only patients waiting now | Past patients cannot be decided on |
| "of N waiting patients" for the patient | Not shown | Patients cannot read the rest of the queue |
| Text size and notification settings (optional) | Not built | The app follows the phone's text size, and sends no notifications |

Approving or rejecting a request asks for confirmation, and so does completing a consultation from the queue. On the video, Complete Consultation ends the call with one tap and shows the result, at the owner's request. The specification asks for a confirmation there too.

## Calling, 22 December 2026

- Call Next opens the video as soon as the server confirms the call. Back returns to the queue without ending the call, and Join Simulated Video opens it again.
- The red Hang Up button, for the doctor or the patient, completes the consultation for both. It cannot be undone. Losing the connection does not complete it.
- The called patient sees a full-screen incoming call over any page. Join Video opens the video. Not Now only hides it and returns to My Queue. A green bar at the top of every tab then says that the doctor is waiting, with a Join button, until the call ends. My Queue offers Join Simulated Video too, and the consultation goes on. It appears once for each call, and closes if the doctor ends the call first.
- The phone rings and vibrates until the patient answers, taps Not Now or the call ends, for one minute at most. It follows the phone's settings: silent mode, ringer volume and vibration. Android plays the user's own ringtone. iOS does not give apps that ringtone, so the iPhone plays `assets/ringtone.wav`, made by `tools/make_ringtone.py`.
- The clock on the video starts when both people are connected. `markConnected` asks LiveKit whether both are there and saves `callConnectedAt` once, so both phones show the same time. Duration in the result and in History counts from then, and says Not connected if they never were. Waiting times and the EMA still count from Call Next, because the doctor is busy from then on.
- There is no push notification, so the call appears only while the app is open.
- The rings stay still when the phone is set to reduce motion.

## Home screens, 23 December 2026

- Both homes start with a large purple card for the main thing to do: General Practitioner for the patient, Queue Management for the doctor. The whole card can be tapped.
- The doctor picture is drawn in code (`lib/core/widgets/doctor_illustration.dart`). It shows no real person and needs no licence. Large text hides it, so the words keep the full width.
- A patient who is not in a queue sees three steps under How it works. A waiting patient sees their position and estimate instead, which opens My Queue.

## Other pages, 23 December 2026

- Pages about one thing, and empty lists, share one layout: a round picture, a title and one action (`lib/core/widgets/page_intro.dart`). This covers My Queue without a queue, Request Priority Review, Emergency Help, Profile, ending a consultation, its result, and the doctor's empty lists.
- Login starts with the name and the drawn doctor on purple. This replaces the logo and waves of the concept image. The academic notice stays.
- The doctor's queue shows each estimate at the end of the row, with a beating dot beside the title. An approved patient has the Priority approved label only, without a coloured card.
- The video shows a picture while the other camera is off, on dark purple instead of grey.
- Analytics is unchanged.

## General Practitioner pages, 23 December 2026

- Dr. A has a card with a picture, the number waiting and the estimate. All of it can be tapped. Doctor Details starts with the larger picture and shows the same two numbers. Dr. B and Dr. C are grey rows marked Coming Soon, and still cannot be tapped.
- Kept plain at the owner's request: no boxes inside cards, no second button on a card that can be tapped, and no text that repeats the page title or Coming Soon. The specification's line "Only Dr. A is available" is left out for that reason.
- The pictures are drawn in code and show no real people. Dr. A has the same one on the incoming call and in My Queue.
- A green dot beats beside the number waiting, in My Queue and on Home while the numbers are live. It is grey and still when they may be out of date, and the page says so in words too. It does not beat when the phone is set to reduce motion.

## Waiting time counts down, 23 December 2026

- My Queue and the patient's Home show the estimate in minutes and seconds, counting down from the moment the server made it. Each new estimate starts it again, so it can also go up. "≈", "May change" and "Last updated" stay.
- At zero the first patient sees "You're next", and others see "Longer than expected". Zero does not mean that the doctor is ready.
- Offline the time stands still, in whole minutes. Screen readers hear whole minutes only.
- Doctor pages, and the estimate before joining, still show whole minutes. The prediction and the saved values are unchanged.

## iPhone feel, 24 December 2026

- Nothing pops up in the middle of the screen. Questions, explanations, dates and the Analytics scenario slide up from the bottom as iPhone action sheets (`lib/core/widgets/bottom_sheets.dart`). The owner chose this design from several.
- Giving something up is in the iPhone's red. Everything else is TeleQueue purple. The red is Apple's darker one, for increased contrast, because the usual red fails the contrast check on the sheet.
- Tapping outside a sheet means no.
- Touching something dims it, without ripples. Loading shows the iPhone's wheel. The tab bar has no shape behind the chosen tab.

## Icon, splash screen and speed, 24 December 2026

- The app icon is the login screen's white heart and pulse line on the purple gradient. `python3 tools/make_app_icon.py` makes every size for iOS, and the icons for older Android versions. Android 8 and later use the vector in `android/app/src/main/res/drawable`.
- The splash screen shows the same logo and the name on purple. The phone shows its own copy first (`LaunchScreen.storyboard`), then `lib/app/splash_screen.dart` continues it in the same place until the account and role are known. It adds no waiting time. After a login, the plain loading page is shown instead.
- The beating dot and the ringing circles redraw only themselves. Before, each frame drew the whole page again: 110 to 249 parts, now 1.
- A tab is built when it is first opened. The doctor's History is therefore not read from Firestore at sign-in. Hidden tabs stop their animations and countdowns, and are up to date when shown again.
- Scrolling moves a page that is already drawn.
- `test/performance_test.dart` checks all of this. The numbers count drawn parts in a widget test. They are not times measured on a phone.

## Simplified, 22 December 2026

- Every button, tile, field and card uses one corner radius: `cornerRadius` (12) in `lib/core/theme/app_theme.dart`. Status labels are not buttons, and stay rounded.
- A shortcut that repeated a tab is gone: My Profile and Consultation History on Home, and the Completed list inside Queue Management.
- The connection label shows only while reconnecting.
- The doctor's queue shows the EMA estimate only. The fixed estimate and the model values are not in the app since 23 December 2026. The server still saves both for every entry, and Analytics compares them.
- Analytics keeps the scenario, method, MAE, MBE and chart in view. The comparison and table are under Details.
- Kept because the specification asks for them: the academic notice on Login, the no-treatment notice before joining, "May change" and "Last updated" on the estimate, and the reconnecting warning.

These replace the image and the tables above where they differ.

## Specification v1.2: one doctor, others Coming Soon, 22 December 2026

The project has **one simulated doctor and one queue**. Patients go Home → General Practitioner → doctor list → Doctor Details → Join Queue → My Queue. Priority Review is requested from My Queue only.

- **Dr. A — Demo Doctor** is the only card that works. It shows the real waiting count and the estimate for someone who would join now.
- **Dr. B and Dr. C** are placeholders with a disabled Coming Soon button. They cannot be tapped, also with a screen reader, and have no count, estimate or data. Their names are in `doctor_listing_screen.dart`.
- Several doctors with separate queues are future work only. The report section is `docs/FYP2_Report_Future_Improvement.docx`.

### Patients ahead

Since 30 December 2026, My Queue shows how many patients are ahead as words and as a row of people: the doctor, those ahead, then "You". With more than three ahead, the row ends in a count such as "+5". With large text only the words show. Home shows the words too. The number is the server's position minus one, so it leaves out a patient who is in a call. Covers "Show position and patients ahead" in the proposal, section 5.2.

### Trying again

Since 30 December 2026, a page that cannot load, or has lost its connection, offers a retry (FYP 1 section 6.6). Before, the user had to sign out.

- Nothing to show: a full message with **Try Again**, after an error or after 10 seconds without an answer. It says that a patient keeps their place.
- Something older to show: the amber notice with a small **Retry**. The app still reconnects by itself.
- Either button shows "Trying..." for up to 5 seconds, then "Still ..." if nothing arrived. It only reads again and never repeats an action such as joining or calling.
- A failed role read at sign-in can be tried again too. An account with no role still sees "Account role unavailable".
- Code: `Reconnect` and `Retrying` (`lib/core/widgets/reconnect.dart`), `OfflineNotice` and `QueueLoading` (`lib/core/widgets/feedback_banner.dart`).
- Tests: RT-T01 to T05 (`test/widget_test.dart`), T06 (`integration_test/queue_test.dart`).

### Alerts about queue changes

Since 30 December 2026, a waiting patient is told when their place changes, or their wait changes by 5 minutes or more, and why. It answers questions 8 and 12 of the FYP 1 questionnaire.

- A banner slides in at the top of any page with a light vibration and leaves after 6 seconds. Tapping it opens My Queue; swiping up closes it. The reason stays under the estimate in My Queue until the next change.
- The server decides what changed and saves it as `lastChange` in the patient's queue entry, in the same transaction as the queue change. Reasons: `PATIENT_LEFT`, `PATIENT_CALLED`, `PRIORITY_APPROVED`, `OWN_PRIORITY_APPROVED`, `CALL_LENGTH`. It never says which patient.
- `waitChangeMinutes` compares both estimates for the same moment, so time that simply passed is not counted.
- No alert for the countdown, for people joining behind, for a request that is still pending, or for changes from before the app was opened.
- Only while the app is open. There are no push notifications.
- Tests: QC-T01 to T05 (`functions/test/changes.test.mjs`), T06 to T08 (`test/widget_test.dart`), T09 (`integration_test/change_test.dart`).

### The waiting count and estimate

Patients cannot read the queue, so the server now saves its totals in `queueSummary/mainDoctor`: `waitingCount`, `estimatedWaitForNewArrival` and `updatedAt`. It does this in the same transaction as each queue change. Every signed-in user can read it, nobody can write it, and it holds nothing about any patient.

This is the only backend addition. The functions' names and inputs, the queue order, Priority Review, the EMA model and the Step 06 evaluation are unchanged.

- The count leaves out the patient in a call. The estimate includes the time left in that call.
- An estimate that is offline or unknown reads "Estimate unavailable". It is unknown when the active call has run past its average and nobody is waiting.
- The totals first appear after the first queue change. The seed script also creates them.

| v1.2 | Built | Reason |
| --- | --- | --- |
| Doctor availability | Shown for Dr. A since 30 December 2026 | See `docs/DOCTOR_STATUS.md` |
| "View Queue / Join Queue" button on the card | The whole card opens Doctor Details | One way to open it |
| Separate P03 Join Queue screen | Joined from Doctor Details | It would repeat the same doctor and button |
| "—" for count and estimate on placeholders | Left out | Coming Soon already says it, with less on the screen |

### Whole minutes only, 31 December 2026

This replaces the minutes and seconds above.

- Seconds looked more exact than an estimate is. My Queue now shows whole minutes inside a ring that empties as the time passes. Part of a minute counts as a whole one, so it never reads "0 min".
- The ring fills again with each new estimate. It is empty when the connection is lost, and gives way to plain text when the phone's text is enlarged.
- "≈" is gone from every page. "Estimated" and "May change" say that the time is not exact, and screen readers hear "about 10 min".

## Blue theme, 31 December 2026

The owner chose medical blue from three options. It replaces the purple named elsewhere in this file.

- Main blue `#1F5FD0`, dark blue `#17489F`, pale blue `#E6EEFC`. White on the main blue has a contrast of 5.8 to 1.
- Backgrounds, borders, grey text, the video page, the drawn doctors, the app icon, both launch screens and the heading of the sample certificate PDF follow it.
- Green, amber and red keep their meanings. Plain information notices moved from blue to blue-green, to stay apart from the theme.

## Less text, 31 December 2026

This replaces the wording and the My Queue layout described elsewhere in this file.

- My Queue shows the position, the row of people and the ring. The order rule, "may change" and "Last updated" are behind the info button.
- A change is one short line, in the banner and in My Queue: "+10 min · Another patient has priority".
- Notices are short: "Doctor offline", "May be out of date" with Retry.
- Home shows the position and the minutes. Greetings and helper sentences that repeated the page are gone.
- Kept in full: the prototype and emergency notices, the fictional-text rule for sample certificates, and the questions before leaving the queue or ending a call.
- Screen readers still hear how many patients are ahead. Enlarged text shows it in words, because the row of people does not fit.

## Test results, 22 December 2026

- App: 40 of 40 pass, including the disabled placeholders, equal button corners, contrast, labels, touch size, a small phone with double-size text, and landscape.
- Server: 59 of 59 pass, one of them new for the totals. The LiveKit outage test ran with its own LiveKit server.
- Step 06 replay: 16 of 16 pass, and the saved results reproduce exactly.
- iPhone 17e simulator, against local emulators: queue, priority, waiting-time and video flows pass.
- Two real iPhones, against local emulators: join, Call Next, video and Complete Consultation work, and Switch Camera works. Details are in `test_evidence/step05/two_iphones.txt`.
- Not tested: Android with this design, and Priority Review on a real phone. `integration_test/camera_test.dart` is updated for the new controls but has not been run.

### Running on real iPhones

The phones and the Mac must be on the same Wi-Fi, not on a hotspot from one of the phones. Only debug builds can reach the local functions, because the iOS library refuses to send sign-in tokens over plain HTTP otherwise.

1. `MAC_ADDRESS=<Mac address> tools/start_emulators.sh`, then `node tools/seed_emulator.mjs`
2. `node tools/phone_proxy.mjs <Mac address> <phone address> <phone address>`
3. `flutter build ios --config-only --debug --dart-define=USE_EMULATORS=true --dart-define=EMULATOR_HOST=<Mac address>`
4. In Xcode, choose each phone and press Run. Repeat step 3 first if any other Flutter command was run, or the app would use the live project.

Evidence in `test_evidence/ui`: `results.txt`, `ios_backend` (real backend) and `ios_screens` (every screen, with stand-in data).

## Sample certificates (23 December 2026)

From UI specification v1.3 (D05A and P07A). The doctor opens the form from the
completion page or a History row; the patient opens their list from Home. See
`SAMPLE_MC.md`.
