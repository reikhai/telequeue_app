# TeleQueue Step 05: implementation record

Implements `TeleQueue_FYP2_Step_05_LiveKit_Video_Consultation.md` v1.0.
**Status, 22 December 2026:** built and tested on local Firebase emulators, a local LiveKit server (1.14.1) and the iPhone 18 Pro simulator (iOS 27.0). **Not deployed.**

**Also run on the Android emulator** (API 36), where TeleQueue sent its own simulated camera picture.

**Also run on two real iPhones** (iPhone 11 and iPhone 13 Pro Max) on one Wi-Fi network, through a whole consultation. See `test_evidence/step05/two_iphones.txt`.

## How it works

1. `callNext` starts the consultation and gives it a room name, `telequeue-{entryId}`.
2. The doctor and the called patient see **Join Simulated Video**. The app asks `getVideoToken` for access, sending only the entry ID.
3. The server checks the role, the active entry and the consultation in one transaction, creates the room for two people, and returns a token for that room, valid for 5 minutes to join.
4. Losing the connection or going back changes nothing in the queue. Since 22 December 2026, at the owner's request, either person hanging up completes the consultation and updates the EMA, as the doctor's **Complete Consultation** does. The guide lets only the doctor complete it.
5. When both are connected, the apps call `markConnected`. The server checks with LiveKit, then saves `callConnectedAt` on the entry once. The shown call time counts from it. `durationMinutes`, waiting times and the EMA still count from `callNext`.
6. After completion, `closeVideoRoom` deletes the room, which disconnects both people, and sets `mediaStatus` from `ENDING` to `CLOSED`.

## Differences from the guide's sample code

| Guide | Built | Reason |
| --- | --- | --- |
| Checks read outside a transaction | One read-only transaction, checked again after the room is created | Closes the race described in guide section 6.2 |
| LiveKit creates rooms on join | Only `getVideoToken` creates rooms; the local server refuses unknown ones | An unexpired token cannot reopen a finished room (tested) |
| Cleanup called from `completeCall` | Separate function triggered by `ENDING`, with automatic retry on Firebase | A LiveKit fault cannot affect completion or the EMA |
| App disconnects if the camera fails | App stays connected and explains | The person can still see and hear |
| `completeCall` for any doctor | Only the doctor and the patient in that call | Guide section 7.1; the patient was added at the owner's request |

## Test results

| Test | Result | Tested by |
| --- | --- | --- |
| VID-T01 Waiting patient denied | Pass | Backend, iOS (no button) |
| VID-T02 Called patient gets a token for that room | Pass | Backend |
| VID-T03 Other patient denied | Pass | Backend |
| VID-T04 Other accounts denied | Pass | Backend |
| VID-T05 Second `callNext` rejected | Pass | Backend |
| VID-T06 Doctor and patient in one room | Pass | iOS simulator with a second participant in Chrome using a fake camera. Audio both ways, video received by the app. On the Android emulator, video was sent both ways. On two real iPhones, both connected and both sent audio and camera video. The tester confirmed that each could see and hear the other |
| VID-T07 Microphone and camera controls | Pass | iOS: microphone. Android emulator: microphone and simulated camera, no server change. Real iPhone: Switch Camera |
| VID-T08 Patient drops out, call stays active | Pass | iOS |
| VID-T09 Doctor leaves and rejoins | Pass | iOS, before hanging up completed the call. Going back and rejoining now passes in app tests; not yet repeated on a device |
| Call time starts only when both are connected, once | Pass | Backend, with two browsers in one LiveKit room; app tests. Not yet on a device |
| Either person hangs up: one completion, nobody else can | Pass | Backend, app tests. Not yet on a device |
| VID-T10 Completion: one CALL_END, one EMA update | Pass | Backend, iOS |
| VID-T11 Repeated completion does nothing | Pass | Backend |
| VID-T12 Approval does not interrupt the call | Pass | Backend, iOS |
| VID-T13 Ended call denied | Pass | Backend |
| VID-T14 Room closed, both disconnected, cleanup retried | Pass | Backend, iOS |
| VID-T15 Changed or expired token rejected | Pass | Backend (changed); expired checked by hand |
| VID-T16 Camera refused, call unaffected | Pass | App, iOS (permission revoked, and no camera present) |
| VID-T17 Approval and `callNext` together | Pass | Backend |
| VID-T18 Signed-out request rejected | Pass | Backend |
| VID-T19 Client writes denied | Pass | Backend |

- Backend: 58 of 58 pass, 12 of them for video. One test stops LiveKit during a call to check that the queue is unaffected and cleanup can be repeated.
- App: 29 of 29 pass.
- iOS: the video flow passes, and the Step 02, 03 and 04 flows still pass.

Evidence in `test_evidence/step05`: `backend_results.txt`, `access_and_audit.txt` and eight screenshots in `ios`. The green picture in the screenshots is Chrome's fake camera.

## Secrets

The LiveKit key and secret are only in `functions/.secret.local`, with a copy in `livekit.local.yaml` for the local server. Both are ignored by Git and never deployed. The secret was made randomly for this Mac. The app never receives it.

## Run it

`tools/start_emulators.sh` now also starts LiveKit (`brew install livekit` on a new Mac). The other commands are unchanged.

`integration_test/video_test.dart` needs a second participant started by a script, so it is not part of `all_test.dart`.

On the Android emulator, video with the local LiveKit server also needs these two commands:
`adb reverse tcp:7880 tcp:7880` and `adb reverse tcp:7881 tcp:7881`

## For a two-phone demonstration

Phones cannot reach the local servers, which only accept connections from this Mac. It needs:

1. The Firebase Blaze plan, with the functions, rules and indexes deployed.
2. A LiveKit Cloud test project, with its values set by `firebase functions:secrets:set` for `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` and `LIVEKIT_WS_URL`.
3. Automatic room creation turned off in the LiveKit project, if it offers that setting. Otherwise an unexpired token could reopen a finished room for up to 5 minutes.
4. `systemState/mainDoctor` created as described in Step 04.

## Limitations

- If the doctor's account is lost during a call, no other account can complete it. The guide suggests a test-only recovery action, which is not built.
- App Check and rate limiting are not set up.
