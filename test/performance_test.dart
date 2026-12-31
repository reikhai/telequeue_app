import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telequeue_app/app/splash_screen.dart';
import 'package:telequeue_app/app/telequeue_app.dart';
import 'package:telequeue_app/features/auth/presentation/login_screen.dart';
import 'package:telequeue_app/services/queue_service.dart';

import 'widget_test.dart'
    show
        FakeAccounts,
        FakePriority,
        FakeQueue,
        FakeSampleMc,
        FakeVideo,
        entryAt;

class CountingQueue extends FakeQueue {
  int historyReads = 0;

  @override
  Stream<Live<List<QueueEntry>>> completedCalls() {
    historyReads++;
    return super.completedCalls();
  }
}

/// Signed in already when the app opens, with a role that takes a while.
class ReturningAccounts extends FakeAccounts {
  final role = Completer<String?>();

  @override
  Stream<String?> get uidChanges => Stream.value('patient');
  @override
  Future<String?> fetchRole(String uid) => role.future;
}

// Unlike in widget_test.dart, animations run here, so nothing ever settles.
void main() {
  late CountingQueue queue;
  setUp(() {
    queue = CountingQueue()
      ..marker.set('entry2')
      ..entry.set(entryAt(2))
      ..waiting.set([for (var i = 1; i <= 10; i++) entryAt(i)]);
  });

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester tester, FakeAccounts accounts) =>
      tester.pumpWidget(
        TeleQueueApp(
          accounts: accounts,
          queue: queue,
          priority: FakePriority(),
          video: FakeVideo(),
          sampleMc: FakeSampleMc(),
        ),
      );

  Future<void> signIn(WidgetTester tester, String user) async {
    final accounts = FakeAccounts();
    await start(tester, accounts);
    await tester.pump();
    await accounts.signIn('$user@example.test', 'correct');
    await wait(tester);
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await wait(tester);
  }

  /// The most parts drawn again in any of the next frames.
  Future<int> mostRedrawn(WidgetTester tester) async {
    var most = 0;
    for (var i = 0; i < 30; i++) {
      var drawn = 0;
      debugOnProfilePaint = (_) => drawn++;
      await tester.pump(const Duration(milliseconds: 16));
      debugOnProfilePaint = null;
      if (drawn > most) most = drawn;
    }
    return most;
  }

  for (final (user, tab) in [
    ('patient', 'Home'),
    ('doctor', 'Queue'),
  ]) {
    testWidgets('the live dot does not redraw the page: $user $tab', (
      tester,
    ) async {
      // A saved estimate stands still, so only the dot moves.
      queue.entry.set(
        const QueueEntry(
          id: 'entry2',
          state: 'WAITING',
          arrivalSequence: 2,
          position: 2,
        ),
      );
      await signIn(tester, user);
      await openTab(tester, tab);
      expect(tester.binding.hasScheduledFrame, isTrue);
      expect(await mostRedrawn(tester), 1);
    });
  }

  testWidgets('a hidden tab stops its animations and clocks', (tester) async {
    await signIn(tester, 'patient');
    await openTab(tester, 'Queue'); // the ring's clock
    await openTab(tester, 'Home'); // the live dot
    expect(tester.binding.hasScheduledFrame, isTrue);
    await openTab(tester, 'Profile');
    for (var i = 0; i < 5; i++) {
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(seconds: 1));
    }
    await openTab(tester, 'Home');
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('scrolling moves the page without drawing it again', (
    tester,
  ) async {
    await signIn(tester, 'doctor');
    await openTab(tester, 'Queue');
    final page = find.text('P001');
    final before = tester.getTopLeft(page).dy;
    final parts = <RenderObject>{};
    final gesture = await tester.startGesture(tester.getCenter(page));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    debugOnProfilePaint = parts.add;
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    debugOnProfilePaint = null;
    await gesture.up();
    expect(tester.getTopLeft(page).dy, lessThan(before));
    expect(parts, isNot(contains(tester.renderObject(page))));
  });

  testWidgets('History is read when first opened, and once', (tester) async {
    await signIn(tester, 'doctor');
    expect(queue.historyReads, 0);
    for (final tab in ['History', 'Home', 'History']) {
      await openTab(tester, tab);
      expect(queue.historyReads, 1);
    }
  });

  testWidgets('the splash screen stays until the role is known', (
    tester,
  ) async {
    final accounts = ReturningAccounts();
    await start(tester, accounts);
    expect(find.byType(SplashScreen), findsOneWidget);
    await wait(tester);
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    // Where LaunchScreen.storyboard puts them.
    final middle = tester.getCenter(find.byType(Scaffold));
    expect(tester.getCenter(find.byIcon(Icons.favorite)), middle);
    expect(
      tester.getCenter(find.text('TeleQueue')),
      middle + const Offset(0, 84),
    );
    accounts.role.complete('PATIENT');
    await wait(tester);
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('Hello, Patient'), findsOneWidget);
    // The time and battery are dark again, or they would vanish on the page.
    expect(SystemChrome.latestStyle, SystemUiOverlayStyle.dark);
  });
}
