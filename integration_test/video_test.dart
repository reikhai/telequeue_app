// The video consultation on a device, against the local emulators and LiveKit.
// See queue_test.dart.
//
// A second participant must join when this prints "PEER_JOIN:<url> <token>" and
// drop out at "PEER_LEAVE", so it needs a host script and is not part of
// all_test.dart. The tokens only work on the local LiveKit server.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:livekit_client/livekit_client.dart' show VideoTrackRenderer;

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('doctor and patient video consultation', (tester) async {
    Future<Map<String, dynamic>> read(String path) async =>
        (await send('GET', 'http://$host:8080/$documents/$path'))['fields']
            as Map<String, dynamic>;
    Future<String> stateOf(String entryId) async =>
        ((await read('queueEntries/$entryId'))['state'] as Map)['stringValue']
            as String;
    Future<int> events() async =>
        ((await send(
                  'GET',
                  'http://$host:8080/$documents/auditEvents?pageSize=100',
                ))['documents']
                as List)
            .length;
    Future<int> completedCalls() async {
      final model =
          ((await read('systemState/mainDoctor'))['prediction']
              as Map)['mapValue'];
      return int.parse(
        ((model['fields'] as Map)['completedCallCount'] as Map)['integerValue']
            as String,
      );
    }

    Future<void> peerJoins(String token, String entryId) async {
      final access =
          (await callAs(token, 'getVideoToken', {'entryId': entryId}))['result']
              as Map;
      debugPrint(
        'PEER_JOIN:${access['url']} ${access['token']}',
        wrapWidth: 4000,
      );
    }

    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    final b = await createUser('Patient B', 'PATIENT');
    final c = await createUser('Patient C', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    for (final patient in [a, b, c]) {
      await callAs(patient, 'joinQueue');
    }
    await tester.pumpWidget(app());

    // The doctor calls A and joins. A is the second participant.
    await signIn(tester, 'Simulated Doctor');
    await waitFor(tester, find.text('Current Queue (3)'));
    await tapText(tester, 'Call Next');
    await waitFor(tester, find.text('With P001'));
    await waitFor(tester, find.text('Join Simulated Video'));
    await shot(tester, 'v1_doctor_in_call');
    final entryA =
        ((await read('systemState/mainDoctor'))['activeEntryId']
                as Map)['stringValue']
            as String;
    await tapText(tester, 'Join Simulated Video');
    await waitFor(tester, find.text('Simulated consultation in progress'));
    await waitFor(tester, find.text('Waiting for other participant'));
    // VID-T16: camera permission is refused, but the call goes on.
    await waitFor(tester, find.textContaining('Camera unavailable'));
    await shot(tester, 'v2_doctor_camera_refused');
    await peerJoins(a, entryA);
    await waitFor(tester, find.byType(VideoTrackRenderer)); // VID-T06
    await tester.pump(const Duration(seconds: 2));
    await shot(tester, 'v3_doctor_sees_patient');

    // VID-T07: media controls change nothing on the server.
    final before = await events();
    await tapControl(tester, 'Mute');
    await waitFor(tester, find.byTooltip('Unmute'));
    await tapControl(tester, 'Unmute');
    await waitFor(tester, find.byTooltip('Mute'));
    expect(await events(), before);

    // VID-T12: approving C does not disturb the call.
    final request = await callAs(c, 'requestPriority');
    await callAs(doctor, 'reviewPriority', {
      'requestId': (request['result'] as Map)['requestId'] as String,
      'decision': 'APPROVED',
    });
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(VideoTrackRenderer), findsOneWidget);
    expect(await stateOf(entryA), 'IN_CALL');

    // VID-T08: the patient drops out. The consultation stays active.
    debugPrint('PEER_LEAVE');
    await waitFor(tester, find.text('Waiting for other participant'));
    expect(await stateOf(entryA), 'IN_CALL');
    expect(await completedCalls(), 0);
    await shot(tester, 'v4_patient_dropped');

    // VID-T09: so does leaving the video, and the doctor can come back.
    await tapControl(tester, 'Leave Video');
    await waitFor(tester, find.text('In call'));
    expect(await stateOf(entryA), 'IN_CALL');
    await waitFor(tester, find.text('Join Simulated Video'));
    await tester.pump(const Duration(seconds: 1));
    await tapText(tester, 'Join Simulated Video');
    await waitFor(tester, find.text('Simulated consultation in progress'));
    await peerJoins(a, entryA);
    await waitFor(tester, find.byType(VideoTrackRenderer));

    // VID-T10, VID-T14: only the doctor's action completes it, once.
    await completeConsultation(tester);
    await waitFor(tester, find.text('Simulated consultation completed'));
    expect(await stateOf(entryA), 'COMPLETED');
    expect(await completedCalls(), 1);
    Future<String> media() async =>
        ((await read('consultations/$entryA'))['mediaStatus']
                as Map)['stringValue']
            as String;
    for (var i = 0; i < 50 && await media() != 'CLOSED'; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(await media(), 'CLOSED');
    await shot(tester, 'v5_doctor_completed');

    // The next call goes to C, who was approved. C uses the app this time.
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.text('Call Next'));
    await tester.pump(const Duration(seconds: 1));
    await signOut(tester);
    await signIn(tester, 'Patient C');
    await waitFor(tester, find.text('You are in the queue'));
    expect(find.text('Join Simulated Video'), findsNothing);
    final entryC =
        ((await callAs(doctor, 'callNext'))['result'] as Map)['entryId']
            as String;
    await waitFor(tester, find.text('Doctor called you'));
    await shot(tester, 'v6_patient_called');
    await tapText(tester, 'Join Simulated Video');
    await waitFor(tester, find.text('Simulated consultation in progress'));
    await peerJoins(doctor, entryC);
    await waitFor(tester, find.byType(VideoTrackRenderer));
    expect(find.text('Complete Consultation'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await shot(tester, 'v7_patient_sees_doctor');

    // The doctor completes on the other device: the patient's video closes.
    await callAs(doctor, 'completeCall');
    await waitFor(tester, find.text('Simulated consultation completed'));
    expect(find.byType(VideoTrackRenderer), findsNothing);
    await shot(tester, 'v8_patient_completed');
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.text('No active queue'));
    expect(await completedCalls(), 2);
    await tester.pump(const Duration(seconds: 1));
    await signOut(tester);
  });
}
