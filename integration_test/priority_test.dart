// Priority Review on a device, against the local emulators. See queue_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('priority review reorders only after approval', (tester) async {
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    void expectOrder(List<String> labels) {
      for (var i = 1; i < labels.length; i++) {
        expect(top(labels[i - 1]), lessThan(top(labels[i])));
      }
    }

    Future<void> goBack() async {
      await tester.tap(find.byType(BackButton));
      await waitFor(tester, find.byType(NavigationBar));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> switchTo(String name) async {
      await signOut(tester);
      await signIn(tester, name);
    }

    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    final b = await createUser('Patient B', 'PATIENT');
    final c = await createUser('Patient C', 'PATIENT');
    final d = await createUser('Patient D', 'PATIENT');
    await createUser('Simulated Doctor', 'DOCTOR');
    await callAs(a, 'joinQueue');
    await callAs(b, 'joinQueue');
    await tester.pumpWidget(app());

    // PR-T01: B asks. The request is pending and B stays second.
    await signIn(tester, 'Patient B');
    await waitFor(tester, find.text('Request Priority Review'));
    await tapText(tester, 'Request Priority Review');
    await waitFor(tester, find.text('Submit Request'));
    await shot(tester, 'p1_request_screen');
    await tapText(tester, 'Submit Request');
    await waitFor(tester, find.text('Pending review'));
    await goBack();
    expect(find.text('Queue position 2'), findsOneWidget);
    expect(countdownFrom(10), findsOneWidget);
    await shot(tester, 'p2_pending_order_unchanged');

    // PR-T09: Emergency Help is guidance only.
    await tapText(tester, 'Emergency Help');
    await waitFor(tester, find.text('TeleQueue cannot help in an emergency.'));
    await shot(tester, 'p3_emergency_help');
    await tapText(tester, 'Back to Queue');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Queue position 2'), findsOneWidget);

    // PR-T03: the doctor approves B, who moves ahead of A.
    await switchTo('Simulated Doctor');
    await waitFor(tester, find.text('Pending review'));
    expectOrder(['P001', 'P002']);
    await openReviews(tester);
    await shot(tester, 'p4_doctor_pending');
    await tapAndConfirm(tester, 'Approve', 'Yes, Approve');
    await waitFor(tester, find.text('Approved (1)'));
    await goBack();
    await openTab(tester, 'Queue');
    await waitFor(tester, find.text('Priority approved'));
    await callAs(c, 'joinQueue');
    await waitFor(tester, find.text('Current Queue (3)'));
    expect(find.text('Pending review'), findsNothing);
    expectOrder(['P002', 'P001', 'P003']);
    await shot(tester, 'p5_doctor_approved');

    await switchTo('Patient B');
    await waitFor(tester, find.text('Approved'));
    expect(find.text('Queue position 1'), findsOneWidget);
    expect(find.text("You're next"), findsOneWidget);
    await shot(tester, 'p6_patient_approved');

    // PR-T04: C is rejected and keeps the normal place.
    await callAs(c, 'requestPriority');
    await switchTo('Simulated Doctor');
    await openReviews(tester);
    await tapAndConfirm(tester, 'Reject', 'Yes, Reject');
    await waitFor(tester, find.text('Rejected (1)'));
    expect(find.text('Reject'), findsNothing);
    await goBack();
    await openTab(tester, 'Queue');
    await waitFor(tester, find.text('Rejected'));
    expectOrder(['P002', 'P001', 'P003']);
    await shot(tester, 'p7_doctor_rejected');

    // PR-T05: D is approved during B's call. The call is not interrupted.
    await callNextFromQueue(tester);
    await waitFor(tester, find.text('Current Queue (2)'));
    await callAs(d, 'joinQueue');
    await callAs(d, 'requestPriority');
    await openReviews(tester);
    await tapAndConfirm(tester, 'Approve', 'Yes, Approve');
    await waitFor(tester, find.text('Approved (1)'));
    await goBack();
    await openTab(tester, 'Queue');
    await waitFor(tester, find.text('Priority approved'));
    expect(find.text('In call'), findsOneWidget);
    expect(find.text('P002'), findsNothing);
    expectOrder(['P004', 'P001', 'P003']);
    await shot(tester, 'p8_approved_during_call');

    await switchTo('Patient C');
    await waitFor(tester, find.text('Rejected'));
    expect(find.text('Queue position 3'), findsOneWidget);
    await shot(tester, 'p9_patient_rejected');
    await signOut(tester);
  });
}
