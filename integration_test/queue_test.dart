// Runs the real app against the local emulators. First: tools/start_emulators.sh
//   flutter test integration_test/queue_test.dart -d <device> \
//     --dart-define=USE_EMULATORS=true
// Clears the LOCAL emulator's Firestore data before running.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:telequeue_app/core/widgets/feedback_banner.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('queue updates live for patient and doctor', (tester) async {
    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    await createUser('Patient B', 'PATIENT');
    final c = await createUser('Patient C', 'PATIENT');
    await createUser('Simulated Doctor', 'DOCTOR');
    await callAs(a, 'joinQueue');

    await tester.pumpWidget(app());

    // B joins in the app, behind A. C then joins on another phone.
    await waitFor(tester, find.text('Login'));
    await shot(tester, '0_sign_in');
    await signIn(tester, 'Patient B');
    await waitFor(tester, find.text('No active queue'));
    await shot(tester, '1_patient_not_joined');
    // P02A: the list shows the real queue, and only one doctor works.
    await openTab(tester, 'Home');
    await tapText(tester, 'General Practitioner');
    await waitFor(tester, find.text('≈ 10 min'));
    await tester.tap(find.text('Dr. B'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Choose a doctor'), findsOneWidget);
    await shot(tester, '1b_doctor_list');
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    await joinFromHome(tester);
    await waitFor(tester, countdownFrom(10));
    expect(find.text('Queue position 2'), findsOneWidget);
    await callAs(c, 'joinQueue');
    await shot(tester, '2_patient_waiting');

    // S02-T12: losing the connection must be visible, then recover.
    await FirebaseFirestore.instance.disableNetwork();
    await waitFor(tester, find.byType(OfflineNotice));
    await shot(tester, '3_patient_offline');
    // RT-T06: Retry really connects again. Nothing else does here.
    await tester.tap(find.text('Retry'));
    for (
      var i = 0;
      i < 100 && find.byType(OfflineNotice).evaluate().isNotEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(OfflineNotice), findsNothing);

    // A cancels on another phone: B moves up without doing anything.
    await callAs(a, 'cancelQueue');
    await waitFor(tester, find.text("You're next"));
    expect(find.text('Queue position 1'), findsOneWidget);
    await shot(tester, '4_patient_moved_up');

    // The doctor sees B then C, and a new arrival appears by itself.
    await signOut(tester);
    await signIn(tester, 'Simulated Doctor');
    await waitFor(tester, find.text('Current Queue (2)'));
    await callAs(a, 'joinQueue');
    await waitFor(tester, find.text('Current Queue (3)'));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('P002'), lessThan(top('P003')));
    expect(top('P003'), lessThan(top('P004')));
    await shot(tester, '5_doctor_waiting_list');

    // The doctor calls the first patient, B.
    await callNextFromQueue(tester);
    await waitFor(tester, find.text('Current Queue (2)'));
    expect(find.text('P002'), findsNothing);
    await shot(tester, '6_doctor_in_call');

    await signOut(tester);
    await signIn(tester, 'Patient B', tab: null);
    await waitFor(tester, find.text('Incoming video call'));
    await shot(tester, '7a_patient_incoming_call');
    await tapText(tester, 'Not Now');
    await waitFor(tester, find.text('Doctor called you'));
    expect(find.text('Cancel Queue'), findsNothing);
    await shot(tester, '7_patient_in_call');

    await signOut(tester);
    await signIn(tester, 'Simulated Doctor');
    await waitFor(tester, find.text('In call'));
    await completeConsultation(tester);
    await waitFor(tester, find.text('Duration'));
    await shot(tester, '8a_completion_summary');
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.text('Call Next'));
    await openTab(tester, 'History');
    await waitFor(tester, find.text('P002'));
    await waitFor(tester, find.text('Not connected')); // no video here
    await shot(tester, '8b_doctor_history');
    await shot(tester, '8_doctor_completed');

    // B is free to join again, at the back, and cancels in the app.
    await signOut(tester);
    await signIn(tester, 'Patient B');
    await waitFor(tester, find.text('No active queue'));
    await joinFromHome(tester);
    // B's call lasted seconds, so the average fell from 10 to about 9 min.
    await waitFor(tester, countdownFrom(19));
    await tapText(tester, 'Cancel Queue');
    await waitFor(tester, find.text('Leave the queue?'));
    await shot(tester, '9_patient_cancel_confirm');
    await tapText(tester, 'Leave');
    await waitFor(tester, find.text('No active queue'));

    await signOut(tester);
  });
}
