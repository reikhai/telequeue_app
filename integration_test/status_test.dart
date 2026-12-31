// The doctor's online/offline status on the real app and local emulators.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('DS-T12: going offline and back online reaches the patients', (
    tester,
  ) async {
    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    await createUser('Patient B', 'PATIENT');
    await createUser('Patient C', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    await callAs(a, 'joinQueue');
    await tester.pumpWidget(app());

    await signIn(tester, 'Simulated Doctor', tab: 'Home');
    await waitFor(tester, find.text('Online'));
    await shot(tester, 'ds1_doctor_online');
    await tapText(tester, 'Online');
    await waitFor(tester, find.text('Go offline?'));
    await shot(tester, 'ds2_doctor_sheet');
    await tapText(tester, 'Go Offline');
    await waitFor(tester, find.text('Offline'));
    await shot(tester, 'ds3_doctor_offline');
    await openTab(tester, 'Queue');
    await waitFor(tester, find.text('Paused'));
    await shot(tester, 'ds4_doctor_queue');
    await signOut(tester);

    // B cannot join.
    await signIn(tester, 'Patient B', tab: 'Home');
    await tapText(tester, 'General Practitioner');
    await waitFor(tester, find.text('Offline'));
    await shot(tester, 'ds5_patient_doctor_list');
    await tapText(tester, 'Dr. A — Demo Doctor');
    await waitFor(tester, find.text('Join Queue'));
    await shot(tester, 'ds6_patient_doctor_details');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Join Queue'))
          .enabled,
      isFalse,
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(BackButton));
      await tester.pump(const Duration(seconds: 1));
    }
    await signOut(tester);

    // A keeps the place, and sees the doctor come back by itself.
    await signIn(tester, 'Patient A');
    await waitFor(tester, find.text('Paused'));
    await shot(tester, 'ds7_patient_waiting');
    await callAs(doctor, 'doctorHeartbeat');
    await callAs(doctor, 'setDoctorOnline', {'isOnline': true});
    await waitFor(tester, find.text("You're next"));
    await shot(tester, 'ds8_patient_resumed');

    // DS-T19: no more reports, as when the doctor's app is closed or has no
    // connection. This takes about a minute of real time.
    for (var i = 0; i < 80 && find.text('Paused').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Paused'), findsOneWidget);
    await shot(tester, 'ds9_patient_doctor_lost');
    await callAs(doctor, 'doctorHeartbeat');
    await waitFor(tester, find.text("You're next"));
    await signOut(tester);
  });
}
