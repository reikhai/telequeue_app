# Step 01 test log

**Date:** 22 December 2026
**Method:** automated on-device tests of the app's real screens and sign-in code.
**Backend:** local Firebase Auth and Firestore emulators with synthetic accounts, **not** the live `telequeue-644f8` project.
**Rules:** the project's `firestore.rules`. The rules published on the live project were read on the same day and have the same content.
**Devices:** Android emulator (Pixel, API 36); iPhone 18 Pro simulator (iOS 27.0).

| Test | Check | Android | iOS | Screenshot |
| --- | --- | --- | --- | --- |
| S01-T01 | Patient sign-in shows Patient Home | Pass | Pass | T01_T07.png |
| S01-T02 | Doctor sign-in shows Doctor Home | Pass | Pass | T02.png |
| S01-T03 | Wrong password shows a generic error, no access | Pass | Pass | T03.png |
| S01-T04 | Sign out returns to the login screen | Pass | Pass | T04.png |
| S01-T05 | Removed profile blocks access | Pass | Pass | T05.png |
| S01-T06 | Patient's edit of own role is refused (`permission-denied`) and the role is unchanged | Pass | Pass | None (no screen for this) |
| S01-T07 | Patient Home shows no Doctor action | Pass | Pass | T01_T07.png |

## Live project (`telequeue-644f8`)

Checked by hand on Android: T01, T02 and T04 passed.
Not yet tested on the live project: T03, T05, T06 and T07 on Android; all tests on iOS.
