// Waiting-time estimates on a device, against the local emulators. See
// queue_test.dart.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:telequeue_app/core/widgets/feedback_banner.dart';

import 'helpers.dart';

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
    await tapText(tester, 'Prediction details');
    await waitFor(tester, find.textContaining('EMA 20 min, fixed 20 min'));
    await waitFor(tester, find.textContaining('EMA average: 10.0 min'));
    await shot(tester, 'e1_doctor_idle');

    // ETA-02: 4 minutes into A's call, B waits about 6 more.
    await tapText(tester, 'Call Next');
    await waitFor(tester, find.text('In call'));
    // A few seconds over, in case the device's clock runs ahead.
    await backdateCall(const Duration(minutes: 4, seconds: 5));
    await callAs(d, 'joinQueue');
    await waitFor(tester, find.textContaining('EMA 6 min, fixed 6 min'));
    await shot(tester, 'e2_doctor_active_call');

    // ETA-03: a call of just under 20 minutes moves the EMA to about 11.
    await backdateCall(const Duration(minutes: 19, seconds: 50));
    await completeConsultation(tester);
    await tapText(tester, 'Return to Queue');
    await waitFor(tester, find.textContaining('EMA average: 11.0 min'));
    await waitFor(tester, find.textContaining('EMA 22 min, fixed 20 min'));
    expect(find.textContaining('Completed calls: 1'), findsOneWidget);
    await shot(tester, 'e3_doctor_ema_updated');

    // The patient sees the EMA estimate only.
    await signOut(tester);
    await signIn(tester, 'Patient D');
    await waitFor(tester, find.text('≈ 22 min'));
    expect(find.text('≈ 20 min'), findsNothing);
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
    expect(find.text('≈ 22 min'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await shot(tester, 'e6_patient_pending');
    await callAs(doctor, 'reviewPriority', {
      'requestId': (response['result'] as Map)['requestId'] as String,
      'decision': 'APPROVED',
    });
    await waitFor(tester, find.text('Approved'));
    await waitFor(tester, find.text('≈ 0 min'));
    expect(find.text('1'), findsOneWidget);
    await shot(tester, 'e7_patient_approved');

    await signOut(tester);
  });
}
