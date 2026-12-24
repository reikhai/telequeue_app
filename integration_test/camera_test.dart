// The camera and microphone buttons (VID-T07) on a device that has a camera,
// so not the iPhone simulator. Allow both permissions first. As in
// video_test.dart, a host script supplies the second participant.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:livekit_client/livekit_client.dart' show VideoTrackRenderer;

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('camera and microphone controls', (tester) async {
    Future<String> entries(String collection) async => (await send(
      'GET',
      'http://$host:8080/$documents/$collection?pageSize=100',
    )).toString();

    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    await callAs(a, 'joinQueue');
    final entryId =
        ((await callAs(doctor, 'callNext'))['result'] as Map)['entryId']
            as String;
    await tester.pumpWidget(app());
    await signIn(tester, 'Simulated Doctor');
    await waitFor(tester, find.text('Join Simulated Video'));
    // Let the permissions be granted.
    await tester.pump(const Duration(seconds: 2));
    await tapText(tester, 'Join Simulated Video');
    await waitFor(tester, find.byTooltip('Stop Camera'));
    await waitFor(tester, find.byType(VideoTrackRenderer)); // own picture
    expect(find.textContaining('unavailable'), findsNothing);

    final access =
        (await callAs(a, 'getVideoToken', {'entryId': entryId}))['result']
            as Map;
    debugPrint(
      'PEER_JOIN:${access['url']} ${access['token']}',
      wrapWidth: 4000,
    );
    for (
      var i = 0;
      i < 100 && find.byType(VideoTrackRenderer).evaluate().length < 2;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(VideoTrackRenderer), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 3));
    await shot(tester, 'c1_both_cameras');

    final queueBefore = await entries('queueEntries');
    final auditBefore = await entries('auditEvents');
    await tapControl(tester, 'Stop Camera');
    await waitFor(tester, find.byTooltip('Start Camera'));
    await waitFor(tester, find.byType(VideoTrackRenderer)); // only the other
    await shot(tester, 'c2_own_camera_off');
    await tapControl(tester, 'Start Camera');
    await waitFor(tester, find.byTooltip('Stop Camera'));
    await tapControl(tester, 'Mute');
    await waitFor(tester, find.byTooltip('Unmute'));
    await tapControl(tester, 'Unmute');
    await waitFor(tester, find.byTooltip('Mute'));
    expect(await entries('queueEntries'), queueBefore);
    expect(await entries('auditEvents'), auditBefore);

    await tapText(tester, 'Complete Consultation');
    await waitFor(tester, find.text('Simulated consultation completed'));
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.text('Call Next'));
    await tester.pump(const Duration(seconds: 1));
    await signOut(tester);
  });
}
