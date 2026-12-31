// Waiting-time estimates on a device, against the local emulators. See
// queue_test.dart.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:telequeue_app/core/widgets/feedback_banner.dart';

import 'helpers.dart';

/// The server's model, which the app does not show. Read as the doctor.
Future<Map<String, dynamic>> model() async {
  final state = await FirebaseFirestore.instance
      .doc('systemState/mainDoctor')
      .get();
  return state.data()!['prediction'] as Map<String, dynamic>;
}

/// Both estimates of the last person waiting, in whole minutes: EMA, fixed.
Future<(int, int)> lastEstimates() async {
  final waiting = await FirebaseFirestore.instance
      .collection('queueEntries')
      .where('state', isEqualTo: 'WAITING')
      .orderBy('position')
      .get();
  final last = waiting.docs.last.data();
  int minutes(String field) => ((last[field] as num) - 1e-6).ceil();
  return (minutes('etaEmaMinutes'), minutes('etaFixedMinutes'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('estimates adapt after a completed call', (tester) async {
    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    final b = await createUser('Patient B', 'PATIENT');
    final c = await createUser('Patient C', 'PATIENT');
    final d = await createUser('Patient D', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    for (final patient in [a, b, c]) {
      await callAs(patient, 'joinQueue');
    }
    await tester.pumpWidget(app());

    // ETA-01: idle doctor, both methods agree.
    await signIn(tester, 'Simulated Doctor');
    await openTab(tester, 'Queue');
    await waitFor(tester, find.text('≈ 20 min'));
    expect(await lastEstimates(), (20, 20));
    expect((await model())['emaMeanMin'], closeTo(10, 0.05));
    await shot(tester, 'e1_doctor_idle');

    // ETA-02: 4 minutes into A's call, B waits about 6 more.
    await callNextFromQueue(tester);
    // A few seconds over, in case the device's clock runs ahead.
    await backdateCall(const Duration(minutes: 4, seconds: 5));
    await callAs(d, 'joinQueue');
    await waitFor(tester, find.text('≈ 6 min'));
    await shot(tester, 'e2_doctor_active_call');

    // ETA-03: a call of just under 20 minutes moves the EMA to about 11.
    await backdateCall(const Duration(minutes: 19, seconds: 50));
    await completeConsultation(tester);
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.text('≈ 22 min'));
    expect(await lastEstimates(), (22, 20));
    expect((await model())['emaMeanMin'], closeTo(11, 0.05));
    expect((await model())['completedCallCount'], 1);
    await shot(tester, 'e3_doctor_ema_updated');

    // The patient sees the EMA estimate only.
    await signOut(tester);
    await signIn(tester, 'Patient D');
    await waitFor(tester, countdownFrom(22));
    expect(countdownFrom(20), findsNothing);
    expect(find.textContaining('Last updated'), findsOneWidget);
    await shot(tester, 'e4_patient_estimate');

    // ETA-16: a saved copy is never shown as current.
    await FirebaseFirestore.instance.disableNetwork();
    await waitFor(tester, find.byType(OfflineNotice));
    await shot(tester, 'e5_patient_offline');
    await FirebaseFirestore.instance.enableNetwork();

    // ETA-05: asking changes nothing. ETA-06: approval does.
    final response = await callAs(d, 'requestPriority');
    await waitFor(tester, find.text('Pending review'));
    expect(countdownFrom(22), findsOneWidget);
    expect(find.text('Queue position 3'), findsOneWidget);
    await shot(tester, 'e6_patient_pending');
    await callAs(doctor, 'reviewPriority', {
      'requestId': (response['result'] as Map)['requestId'] as String,
      'decision': 'APPROVED',
    });
    await waitFor(tester, find.text('Approved'));
    await waitFor(tester, find.text("You're next"));
    expect(find.text('Queue position 1'), findsOneWidget);
    await shot(tester, 'e7_patient_approved');

    await signOut(tester);
  });
}
