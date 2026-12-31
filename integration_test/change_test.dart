// The alerts about queue changes, on the real app and local emulators.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('QC-T09: the patient is told what changed and why', (
    tester,
  ) async {
    await resetBackend();
    final a = await createUser('Patient A', 'PATIENT');
    final b = await createUser('Patient B', 'PATIENT');
    final c = await createUser('Patient C', 'PATIENT');
    final d = await createUser('Patient D', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    for (final patient in [a, b, c, d]) {
      await callAs(patient, 'joinQueue');
    }
    await tester.pumpWidget(app());
    await signIn(tester, 'Patient C', tab: 'Home');
    await waitFor(tester, find.text('2 patients ahead of you'));

    // On Home: B leaves on another phone.
    await callAs(b, 'cancelQueue');
    await waitFor(tester, find.text('You moved up 1 place'));
    await shot(tester, 'qc1_home_moved_up');

    // On My Queue: D is approved and overtakes A and C.
    await openTab(tester, 'Queue');
    final request = await callAs(d, 'requestPriority');
    await callAs(doctor, 'reviewPriority', {
      'requestId': (request['result'] as Map)['requestId'] as String,
      'decision': 'APPROVED',
    });
    await waitFor(tester, find.text('You moved back 1 place'));
    await shot(tester, 'qc2_queue_moved_back');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('You moved back 1 place'), findsNothing);
    await waitFor(
      tester,
      find.text(
        'Back 1 place, 10 min longer: the doctor approved a Priority Review',
      ),
    );
    await shot(tester, 'qc3_reason_stays');
    await signOut(tester);
  });
}
