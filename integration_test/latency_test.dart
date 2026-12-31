// NFR03: how long a change made on another phone takes to reach the patient's
// screen. Run it with tools/measure_latency.sh. It measures and reports; there
// is no limit to pass, because the report claims no service level.
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

const _samples = 25;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final random = Random(1);

  /// Milliseconds from sending [action] until [shown] is true on the screen,
  /// and until the server's answer came back. One clock measures both.
  Future<({int screen, int answer})> measure(
    WidgetTester tester,
    Future<void> Function() action,
    bool Function() shown,
  ) async {
    // Changes do not arrive in step with the app's frames.
    await tester.pump(Duration(milliseconds: 300 + random.nextInt(200)));
    expect(shown(), isFalse);
    final clock = Stopwatch()..start();
    int? answer;
    final sent = action().then((_) => answer = clock.elapsedMilliseconds);
    while (!shown()) {
      if (clock.elapsed > const Duration(seconds: 20)) fail('Never shown');
      await tester.pump(const Duration(milliseconds: 5));
    }
    final screen = clock.elapsedMilliseconds;
    await sent;
    return (screen: screen, answer: answer!);
  }

  void report(String event, List<({int screen, int answer})> all) {
    // The first use of a function starts it, which is not a normal update.
    final kept = all.skip(1).toList();
    for (final (i, sample) in all.indexed) {
      debugPrint(
        'LATENCY:$event,${i == 0 ? 'warm-up' : i},'
        '${sample.screen},${sample.answer}',
      );
    }
    final screen = [for (final s in kept) s.screen]..sort();
    final answer = [for (final s in kept) s.answer]..sort();
    // The nearest-rank percentile: always a time that was really measured.
    int at(List<int> sorted, double p) =>
        sorted[(p * sorted.length).ceil() - 1];
    debugPrint(
      'SUMMARY:$event,${kept.length},${screen.first},${at(screen, 0.5)},'
      '${at(screen, 0.95)},${screen.last},${at(answer, 0.5)},'
      '${all.first.screen}',
    );
  }

  bool isShown(String text) => find.text(text).evaluate().isNotEmpty;

  testWidgets('NFR03: update latency', (tester) async {
    await resetBackend();
    final others = [
      for (var i = 0; i <= _samples; i++)
        await createUser('Other $i', 'PATIENT'),
    ];
    final patient = await createUser('Patient', 'PATIENT');
    final doctor = await createUser('Simulated Doctor', 'DOCTOR');
    for (final other in others) {
      await callAs(other, 'joinQueue');
    }
    await callAs(patient, 'joinQueue');
    await tester.pumpWidget(app());
    await signIn(tester, 'Patient');
    await waitFor(tester, find.text('Queue position ${others.length + 1}'));

    // The position and the estimate arrive together, in one document.
    final position = <({int screen, int answer})>[];
    for (final (i, other) in others.indexed) {
      position.add(
        await measure(
          tester,
          () => callAs(other, 'cancelQueue'),
          () => isShown('Queue position ${others.length - i}'),
        ),
      );
    }
    report('position_and_estimate', position);

    // Offline and online in turn. An odd _samples ends online.
    final status = <({int screen, int answer})>[];
    for (var i = 0; i <= _samples; i++) {
      final isOnline = i.isOdd;
      status.add(
        await measure(
          tester,
          () => callAs(doctor, 'setDoctorOnline', {'isOnline': isOnline}),
          () => isShown('Paused') != isOnline,
        ),
      );
    }
    report('doctor_status', status);

    // One request per place in the queue, so the patient joins again each time.
    final review = <({int screen, int answer})>[];
    for (var i = 0; i <= _samples; i++) {
      await callAs(patient, 'cancelQueue');
      await waitFor(tester, find.text('No active queue'));
      await callAs(patient, 'joinQueue');
      final request = await callAs(patient, 'requestPriority');
      await waitFor(tester, find.text('Pending review'));
      final requestId = (request['result'] as Map)['requestId'] as String;
      review.add(
        await measure(
          tester,
          () => callAs(doctor, 'reviewPriority', {
            'requestId': requestId,
            'decision': 'APPROVED',
          }),
          () => isShown('Approved'),
        ),
      );
    }
    report('priority_review_status', review);
    await signOut(tester);
  });
}
