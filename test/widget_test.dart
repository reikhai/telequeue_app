import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telequeue_app/app/telequeue_app.dart';
import 'package:telequeue_app/core/theme/app_theme.dart';
import 'package:telequeue_app/core/widgets/feedback_banner.dart';
import 'package:telequeue_app/core/widgets/queue_actions.dart';
import 'package:telequeue_app/features/auth/presentation/login_screen.dart';
import 'package:telequeue_app/features/patient/presentation/patient_shell.dart';
import 'package:telequeue_app/services/account_service.dart';
import 'package:telequeue_app/services/priority_service.dart';
import 'package:telequeue_app/services/queue_service.dart';
import 'package:telequeue_app/services/video_service.dart';

class FakeAccounts implements AccountService {
  final _uids = StreamController<String?>();
  final roles = <String, String>{'patient': 'PATIENT', 'doctor': 'DOCTOR'};
  bool offline = false;
  bool roleReadFails = false;

  @override
  Stream<String?> get uidChanges async* {
    yield null;
    yield* _uids.stream;
  }

  @override
  Future<String?> fetchRole(String uid) async {
    if (roleReadFails) throw Exception('read failed');
    return roles[uid];
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (offline) throw const SignInException(SignInFailure.connection);
    if (password != 'correct') {
      throw const SignInException(SignInFailure.credentials);
    }
    _uids.add(email.split('@').first);
  }

  @override
  Future<void> signOut() async => _uids.add(null);
}

/// A stream that replays its latest value, as Firestore does.
class Feed<T> {
  Feed(this._latest);
  Live<T> _latest;
  final _changes = StreamController<Live<T>>.broadcast();

  void set(T value, {bool isLive = true}) =>
      _changes.add(_latest = Live(value, isLive: isLive));

  Stream<Live<T>> watch() async* {
    yield _latest;
    yield* _changes.stream;
  }
}

class FakeQueue implements QueueService {
  final marker = Feed<String?>(const Live(null));
  final entry = Feed<QueueEntry?>(const Live(null));
  final summary = Feed<QueueSummary?>(
    const Live(QueueSummary(waitingCount: 3, estimatedWaitMinutes: 30)),
  );
  final waiting = Feed<List<QueueEntry>>(const Live([]));
  final state = Feed<DoctorState>(const Live(DoctorState()));
  final completed = Feed<List<QueueEntry>>(const Live([]));
  final calls = <String>[];
  QueueException? failure;

  @override
  Stream<Live<String?>> myMarker(String uid) => marker.watch();
  @override
  Stream<Live<QueueEntry?>> myEntry(String entryId) => entry.watch();
  @override
  Stream<Live<QueueSummary?>> queueSummary() => summary.watch();
  @override
  Stream<Live<List<QueueEntry>>> doctorWaitingList() => waiting.watch();
  @override
  Stream<Live<DoctorState>> doctorState() => state.watch();
  @override
  Stream<Live<List<QueueEntry>>> completedCalls() => completed.watch();

  Future<void> _call(String name) async {
    calls.add(name);
    if (failure != null) throw failure!;
  }

  @override
  Future<void> joinQueue() => _call('joinQueue');
  @override
  Future<void> cancelQueue() => _call('cancelQueue');
  @override
  Future<void> callNext() => _call('callNext');
  @override
  Future<void> completeCall() => _call('completeCall');
}

class FakePriority implements PriorityService {
  final request = Feed<PriorityRequest?>(
    const Live(PriorityRequest(status: 'PENDING')),
  );
  final requests = Feed<Map<String, PriorityRequest>>(const Live({}));
  final calls = <String>[];
  QueueException? failure;

  @override
  Stream<Live<PriorityRequest?>> watchRequest(String requestId) =>
      request.watch();
  @override
  Stream<Live<Map<String, PriorityRequest>>> recentRequests() =>
      requests.watch();

  void setRequests(Map<String, String> statuses) => requests.set({
    for (final MapEntry(key: id, value: status) in statuses.entries)
      id: PriorityRequest(
        status: status,
        requestedAt: DateTime(2026, 12, 22, 10, 15),
      ),
  });

  Future<void> _call(String name) async {
    calls.add(name);
    if (failure != null) throw failure!;
  }

  @override
  Future<void> requestPriority() => _call('request');
  @override
  Future<void> reviewPriority(String requestId, {required bool approve}) =>
      _call('${approve ? 'approve' : 'reject'} $requestId');
}

class FakeVideo implements VideoService {
  final sessions = <FakeSession>[];

  @override
  VideoSession open(String entryId) {
    sessions.add(FakeSession(entryId));
    return sessions.last;
  }
}

class FakeSession extends VideoSession {
  FakeSession(this.entryId);
  final String entryId;
  int connections = 0;
  bool left = false;

  void show(VideoStatus next, {String? error, bool other = false}) {
    status = next;
    this.error = error;
    otherJoined = other;
    notifyListeners();
  }

  @override
  VideoStatus status = VideoStatus.connecting;
  @override
  String? error;
  @override
  String? deviceError;
  @override
  bool microphoneOn = true;
  @override
  bool cameraOn = false;
  @override
  bool otherJoined = false;

  @override
  Widget? buildRemoteVideo() => null;
  @override
  Widget? buildLocalVideo() => null;
  @override
  Future<void> connect() async => connections++;
  @override
  Future<void> setMicrophone(bool on) async {
    microphoneOn = on;
    notifyListeners();
  }

  @override
  Future<void> setCamera(bool on) async {
    deviceError = 'Camera unavailable.';
    notifyListeners();
  }

  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> leave() async => left = true;
  @override
  void dispose() {
    left = true;
    super.dispose();
  }
}

QueueEntry entryAt(
  int position, {
  int? arrival,
  String state = 'WAITING',
  String? request,
  bool approved = false,
}) => QueueEntry(
  id: 'entry${arrival ?? position}',
  state: state,
  arrivalSequence: arrival ?? position,
  position: position,
  etaEmaMinutes: (position - 1) * 10,
  etaFixedMinutes: (position - 1) * 8,
  etaCalculatedAt: DateTime(2026, 12, 22, 10, 30),
  joinedAt: DateTime(2026, 12, 22, 10, position),
  priorityRequestId: request,
  isApproved: approved,
  callStartedAt: state == 'WAITING' ? null : DateTime(2026, 12, 22, 10),
  callEndedAt: state == 'COMPLETED' ? DateTime(2026, 12, 22, 10, 7, 24) : null,
  durationMinutes: state == 'COMPLETED' ? 7.4 : null,
);

bool isEnabled(WidgetTester tester, String label) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    )
    .enabled;

void main() {
  late FakeAccounts accounts;
  late FakeQueue queue;
  late FakePriority priority;
  late FakeVideo video;
  setUp(() {
    // A file loaded in one test cannot be awaited in the next.
    rootBundle.clear();
    accounts = FakeAccounts();
    queue = FakeQueue();
    priority = FakePriority();
    video = FakeVideo();
  });

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  // Step 06: contrast, button labels and touch size on the main screens.
  Future<void> checkAccessible(WidgetTester tester) async {
    final semantics = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  }

  /// From Home, through the service and the doctor list.
  Future<void> openDoctor(WidgetTester tester) async {
    await tapVisible(tester, 'General Practitioner');
    await tapVisible(tester, 'Dr. A — Demo Doctor');
  }

  /// Signs in and opens a tab. Most tests are about the queue.
  Future<void> signIn(
    WidgetTester tester,
    String user, {
    String password = 'correct',
    String tab = 'Queue',
  }) async {
    await tester.pumpWidget(
      TeleQueueApp(
        accounts: accounts,
        queue: queue,
        priority: priority,
        video: video,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '$user@example.test');
    await tester.enterText(find.byType(TextField).last, password);
    await tester.ensureVisible(find.text('Login'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    if (find.byType(NavigationBar).evaluate().isNotEmpty) {
      await openTab(tester, tab);
    }
  }

  testWidgets('S01-T01, T07: Patient sees only patient screens', (
    tester,
  ) async {
    await signIn(tester, 'patient', tab: 'Home');
    expect(find.text('Hello, Patient'), findsOneWidget);
    for (final tab in ['Home', 'Queue', 'Profile']) {
      await openTab(tester, tab);
      expect(find.text('Hello, Test Doctor'), findsNothing);
      expect(find.text('Queue Management'), findsNothing);
      expect(find.text('Call Next'), findsNothing);
    }
    expect(find.text('History'), findsNothing);
  });

  testWidgets('S01-T02: Doctor sees Doctor Home', (tester) async {
    await signIn(tester, 'doctor', tab: 'Home');
    expect(find.text('Hello, Test Doctor'), findsOneWidget);
  });

  testWidgets('S01-T03: wrong password shows a generic error', (tester) async {
    await signIn(tester, 'patient', password: 'wrong');
    expect(
      find.text('Sign-in failed. Check your credentials.'),
      findsOneWidget,
    );
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('S01-T04: sign out, then in as another role', (tester) async {
    await signIn(tester, 'patient');
    await openTab(tester, 'Profile');
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await signIn(tester, 'doctor', tab: 'Home');
    expect(find.text('Hello, Test Doctor'), findsOneWidget);
  });

  testWidgets('S01-T05: missing profile blocks access', (tester) async {
    accounts.roles.remove('patient');
    await signIn(tester, 'patient');
    expect(find.textContaining('Account role unavailable'), findsOneWidget);
  });

  testWidgets('failed profile read blocks access', (tester) async {
    accounts.roleReadFails = true;
    await signIn(tester, 'patient');
    expect(find.textContaining('Account role unavailable'), findsOneWidget);
  });

  testWidgets('unknown role blocks access', (tester) async {
    accounts.roles['patient'] = 'ADMIN';
    await signIn(tester, 'patient');
    expect(find.text('Unrecognised account role.'), findsOneWidget);
  });

  testWidgets('offline sign-in reports a connection error', (tester) async {
    accounts.offline = true;
    await signIn(tester, 'patient');
    expect(find.text('Could not connect. Please try again.'), findsOneWidget);
  });

  testWidgets('patient joins and sees position and estimate', (tester) async {
    await signIn(tester, 'patient', tab: 'Home');
    await openDoctor(tester);
    await tester.tap(find.text('Join Queue'));
    // Keeps waiting until the server's entry arrives.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(queue.calls, ['joinQueue']);
    expect(find.text('You are in the queue'), findsNothing);
    queue.entry.set(entryAt(2));
    queue.marker.set('entry2');
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.text('≈ 10 min'), findsOneWidget);
    expect(
      find.textContaining('May change · Last updated 10:30'),
      findsOneWidget,
    );
    // My Queue opened by itself, for the chosen doctor.
    expect(find.text('With Dr. A'), findsOneWidget);
    expect(find.text('Join Queue'), findsNothing);
  });

  testWidgets('P02A-T01 to T03: one doctor works, the others are Coming Soon', (
    tester,
  ) async {
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Choose a Doctor');
    await checkAccessible(tester);
    expect(find.text('Coming Soon'), findsNWidgets(2));
    // One count and one estimate in total: none on a placeholder.
    expect(find.textContaining('waiting'), findsOneWidget);
    expect(find.textContaining('≈'), findsOneWidget);
    for (final button in tester.widgetList<FilledButton>(
      find.byType(FilledButton),
    )) {
      expect(button.onPressed, isNull);
    }
    final semantics = tester.ensureSemantics();
    for (final name in ['Dr. B', 'Dr. C']) {
      await tester.ensureVisible(find.text(name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Choose a doctor'), findsOneWidget);
      expect(find.text('Doctor Details'), findsNothing);
      // A screen reader hears it as one unavailable button.
      final node = tester.getSemantics(find.text(name)).getSemanticsData();
      expect(node.label, contains('Coming Soon'));
      expect(node.flagsCollection.isEnabled, Tristate.isFalse);
      expect(node.hasAction(SemanticsAction.tap), isFalse);
    }
    semantics.dispose();
    await tester.tap(find.text('Coming Soon').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Choose a doctor'), findsOneWidget);
    expect(queue.calls, isEmpty);

    await tapVisible(tester, 'Dr. A — Demo Doctor');
    expect(find.text('Doctor Details'), findsOneWidget);
    expect(find.text('≈ 30 min'), findsOneWidget);
    expect(
      find.textContaining('does not provide medical treatment'),
      findsOneWidget,
    );
    await checkAccessible(tester);
  });

  testWidgets('P02A-T05: the count updates, and a stale estimate is hidden', (
    tester,
  ) async {
    await signIn(tester, 'patient', tab: 'Home');
    await tapVisible(tester, 'General Practitioner');
    expect(find.text('3 waiting · ≈ 30 min'), findsOneWidget);
    const four = QueueSummary(waitingCount: 4, estimatedWaitMinutes: 40);
    queue.summary.set(four);
    await tester.pumpAndSettle();
    expect(find.text('4 waiting · ≈ 40 min'), findsOneWidget);
    queue.summary.set(four, isLive: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsOneWidget);
    expect(find.text('4 waiting · Estimate unavailable'), findsOneWidget);
    queue.summary.set(null); // no queue event yet
    await tester.pumpAndSettle();
    expect(find.text('— waiting · Estimate unavailable'), findsOneWidget);
  });

  testWidgets('P02B: a patient already in the queue cannot join again', (
    tester,
  ) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient', tab: 'Home');
    await openDoctor(tester);
    expect(find.text('Join Queue'), findsNothing);
    await tapVisible(tester, 'Go to My Queue');
    expect(find.text('You are in the queue'), findsOneWidget);
    expect(queue.calls, isEmpty);
  });

  testWidgets('cancelling needs confirmation', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Cancel Queue');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(queue.calls, isEmpty);
    await tapVisible(tester, 'Cancel Queue');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(queue.calls, ['cancelQueue']);
  });

  testWidgets('a called patient cannot cancel', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await signIn(tester, 'patient');
    expect(find.text('Doctor called you'), findsOneWidget);
    expect(find.text('Cancel Queue'), findsNothing);
  });

  testWidgets('a failed action shows the reason', (tester) async {
    queue.failure = const QueueException('The demo queue is full.');
    await signIn(tester, 'patient', tab: 'Home');
    await openDoctor(tester);
    await tester.tap(find.text('Join Queue'));
    await tester.pumpAndSettle();
    expect(find.text('The demo queue is full.'), findsOneWidget);
    expect(find.text('Join Queue'), findsOneWidget);
  });

  testWidgets('S02-T12: an offline position is not shown as current', (
    tester,
  ) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    expect(find.byType(OfflineNotice), findsNothing);
    queue.entry.set(entryAt(1), isLive: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsOneWidget);
    expect(isEnabled(tester, 'Cancel Queue'), isFalse);
    queue.entry.set(entryAt(1));
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsNothing);
  });

  testWidgets('S02-T12: no saved data shows connecting, not Join', (
    tester,
  ) async {
    queue.marker.set(null, isLive: false);
    await tester.pumpWidget(
      MaterialApp(
        home: PatientShell(
          uid: 'u',
          queue: queue,
          priority: priority,
          video: video,
          onSignOut: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Connecting to the queue...'), findsOneWidget);
    await tester.tap(find.text('Queue'));
    await tester.pump();
    expect(find.text('Connecting to the queue...'), findsOneWidget);
    expect(find.text('Join Queue'), findsNothing);
  });

  testWidgets('doctor buttons follow the call state', (tester) async {
    await signIn(tester, 'doctor');
    expect(find.text('No patients waiting.'), findsOneWidget);
    expect(isEnabled(tester, 'Call Next'), isFalse); // empty queue
    expect(find.text('Complete Consultation'), findsNothing);

    queue.waiting.set([entryAt(1, arrival: 4), entryAt(2, arrival: 7)]);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('P004')).dy,
      lessThan(tester.getTopLeft(find.text('P007')).dy),
    );
    await tester.tap(find.text('Call Next'));
    await tester.pumpAndSettle();

    queue.state.set(const DoctorState(activeEntryId: 'entry4'));
    await tester.pumpAndSettle();
    expect(find.text('In call'), findsOneWidget);
    expect(find.text('Call Next'), findsNothing);
    queue.entry.set(entryAt(1, arrival: 4, state: 'IN_CALL'));
    await tester.tap(find.text('Complete Consultation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not Yet'));
    await tester.pumpAndSettle();
    expect(queue.calls, ['callNext']);

    await tester.tap(find.text('Complete Consultation'));
    await tester.pumpAndSettle();
    expect(find.text('P004'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(FilledButton, 'Complete Consultation'),
    );
    await tester.pumpAndSettle();
    expect(queue.calls, ['callNext', 'completeCall']);
    queue.entry.set(entryAt(1, arrival: 4, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('07 min 24 sec'), findsOneWidget);
    queue.state.set(const DoctorState());
    await tester.tap(find.text('Return to Queue'));
    await tester.pumpAndSettle();
    expect(find.text('Call Next'), findsOneWidget);
  });

  /// Taps an icon-only video control.
  Future<void> tapControl(WidgetTester tester, String name) async {
    await tester.tap(find.byTooltip(name));
    await tester.pumpAndSettle();
  }

  testWidgets('PR-T01: request stays pending without moving the patient', (
    tester,
  ) async {
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Request Priority Review');
    expect(find.textContaining('not for emergencies'), findsOneWidget);
    expect(find.byType(TextField), findsNothing); // never asks for details
    await tapVisible(tester, 'Submit Request');
    expect(priority.calls, ['request']);

    queue.entry.set(entryAt(2, request: 'r1'));
    await tester.pumpAndSettle();
    expect(find.text('Pending review'), findsOneWidget);
    expect(find.text('Submit Request'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.text('≈ 10 min'), findsOneWidget);
    expect(find.text('Pending review'), findsOneWidget);
    expect(find.text('Request Priority Review'), findsNothing);
  });

  testWidgets('patient sees the decision live', (tester) async {
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2, request: 'r1'));
    await signIn(tester, 'patient');
    priority.request.set(const PriorityRequest(status: 'APPROVED'));
    queue.entry.set(entryAt(1, arrival: 2, request: 'r1', approved: true));
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('≈ 0 min'), findsOneWidget);
    priority.request.set(const PriorityRequest(status: 'REJECTED'));
    await tester.pumpAndSettle();
    expect(find.text('Rejected'), findsOneWidget);
  });

  testWidgets('a call ends the chance to request', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Request Priority Review');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('Submit Request'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Request Priority Review'), findsNothing);
  });

  testWidgets('offline: a review cannot be submitted', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Request Priority Review');
    queue.entry.set(entryAt(1), isLive: false);
    await tester.pumpAndSettle();
    expect(isEnabled(tester, 'Submit Request'), isFalse);
  });

  testWidgets('doctor decides requests from waiting patients only', (
    tester,
  ) async {
    queue.waiting.set([entryAt(1), entryAt(2, request: 'r2')]);
    // r9 belongs to a patient who has left the queue.
    priority.setRequests({'r2': 'PENDING', 'r9': 'PENDING'});
    await signIn(tester, 'doctor', tab: 'Home');
    expect(find.text('1 to decide'), findsOneWidget);
    await tapVisible(tester, 'Priority Review');
    expect(find.text('Pending (1)'), findsOneWidget);
    expect(find.text('Now at position 2'), findsOneWidget);
    expect(find.textContaining('Requested 10:15'), findsOneWidget);
    await tapVisible(tester, 'Reject');
    await tapVisible(tester, 'Not Yet');
    expect(priority.calls, isEmpty);
    await tapVisible(tester, 'Reject');
    await tapVisible(tester, 'Yes, Reject');
    await tapVisible(tester, 'Approve');
    await tapVisible(tester, 'Yes, Approve');
    expect(priority.calls, ['reject r2', 'approve r2']);

    // The order on screen comes from the server, not from the tap.
    queue.waiting.set([
      entryAt(1, arrival: 2, request: 'r2', approved: true),
      entryAt(2, arrival: 1),
    ]);
    priority.setRequests({'r2': 'APPROVED', 'r9': 'PENDING'});
    await tester.pumpAndSettle();
    expect(find.text('No pending requests.'), findsOneWidget);
    await tapVisible(tester, 'Approved (1)');
    expect(find.text('Now at position 1'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openTab(tester, 'Queue');
    expect(find.text('Priority approved'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('P002')).dy,
      lessThan(tester.getTopLeft(find.text('P001')).dy),
    );
  });

  testWidgets('a refused decision shows the reason', (tester) async {
    queue.waiting.set([entryAt(1, request: 'r1')]);
    priority.setRequests({'r1': 'PENDING'});
    priority.failure = const QueueException('No longer pending.');
    await signIn(tester, 'doctor', tab: 'Home');
    await tapVisible(tester, 'Priority Review');
    await tapVisible(tester, 'Approve');
    await tapVisible(tester, 'Yes, Approve');
    expect(find.text('No longer pending.'), findsOneWidget);
  });

  testWidgets('PR-T09: Emergency Help only gives guidance', (tester) async {
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Emergency Help');
    expect(find.text('TeleQueue cannot help in an emergency.'), findsOneWidget);
    await tapVisible(tester, 'Back to Queue');
    expect(find.text('2'), findsOneWidget);
    expect(queue.calls, isEmpty);
    expect(priority.calls, isEmpty);
  });

  test('estimates round up without rounding noise', () {
    expect(wholeMinutes(0), '0 min');
    expect(wholeMinutes(13.000000000000002), '13 min');
    expect(wholeMinutes(5.2), '6 min');
    expect(wholeMinutes(null), 'unavailable');
  });

  testWidgets('patient sees one estimate, when it was made, and staleness', (
    tester,
  ) async {
    queue.marker.set('entry3');
    queue.entry.set(entryAt(3));
    await signIn(tester, 'patient');
    expect(find.text('≈ 20 min'), findsOneWidget);
    expect(
      find.textContaining('May change · Last updated 10:30'),
      findsOneWidget,
    );
    expect(find.text('≈ 16 min'), findsNothing); // the fixed estimate
    // ETA-16
    queue.entry.set(entryAt(3), isLive: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsOneWidget);
  });

  testWidgets('doctor sees both estimates and the model', (tester) async {
    queue.waiting.set([entryAt(1), entryAt(2)]);
    queue.state.set(
      const DoctorState(
        model: PredictionModel(
          baselineMeanMin: 10,
          emaMeanMin: 13,
          alpha: 0.3,
          completedCallCount: 1,
        ),
      ),
    );
    await signIn(tester, 'doctor');
    expect(find.textContaining('≈ 10 min wait'), findsOneWidget);
    // Both methods are kept, but closed until the doctor opens them.
    expect(find.textContaining('EMA average'), findsNothing);
    await tapVisible(tester, 'Prediction details');
    expect(find.textContaining('EMA average: 13.0 min'), findsOneWidget);
    expect(
      find.textContaining('P002: EMA 10 min, fixed 8 min'),
      findsOneWidget,
    );
    expect(find.textContaining('Completed calls: 1'), findsOneWidget);
  });

  Future<FakeSession> joinVideo(WidgetTester tester, String role) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    queue.state.set(const DoctorState(activeEntryId: 'entry1'));
    await signIn(tester, role);
    await tapVisible(tester, 'Join Simulated Video');
    return video.sessions.single;
  }

  testWidgets('only a called patient can join the video', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    expect(find.text('Join Simulated Video'), findsNothing);
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('Doctor called you'), findsOneWidget);
    expect(find.text('Join Simulated Video'), findsOneWidget);
  });

  testWidgets('patient video: controls, then completion closes it', (
    tester,
  ) async {
    final session = await joinVideo(tester, 'patient');
    expect(session.entryId, 'entry1');
    session.show(VideoStatus.connected);
    await tester.pumpAndSettle();
    expect(find.text('Simulated consultation in progress'), findsOneWidget);
    expect(find.text('Waiting for other participant'), findsOneWidget);
    expect(find.text('Complete Consultation'), findsNothing);
    await tapControl(tester, 'Mute');
    expect(find.byTooltip('Unmute'), findsOneWidget);
    // VID-T16: a refused camera is explained and the call goes on.
    await tapControl(tester, 'Start Camera');
    expect(find.text('Camera unavailable.'), findsOneWidget);
    expect(queue.calls, isEmpty);

    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Simulated consultation completed'), findsOneWidget);
    expect(session.left, isTrue);
    queue.marker.set(null);
    await tapVisible(tester, 'Return to Queue');
    expect(find.text('No active queue'), findsOneWidget);
  });

  testWidgets('VID-T08/T09: losing or leaving video does not end the call', (
    tester,
  ) async {
    final session = await joinVideo(tester, 'doctor');
    session.show(VideoStatus.lost);
    await tester.pumpAndSettle();
    expect(find.textContaining('consultation still active'), findsOneWidget);
    await tapVisible(tester, 'Reconnect');
    expect(session.connections, 2);
    session.show(VideoStatus.connected, other: true);
    await tester.pumpAndSettle();
    await tapControl(tester, 'Leave Video');
    expect(session.left, isTrue);
    expect(queue.calls, isEmpty);
    expect(find.text('In call'), findsOneWidget);
    expect(find.text('With P001'), findsOneWidget);
    expect(find.text('Join Simulated Video'), findsOneWidget);
  });

  testWidgets('doctor completes from the video screen', (tester) async {
    final session = await joinVideo(tester, 'doctor');
    session.show(VideoStatus.failed, error: 'No active consultation.');
    await tester.pumpAndSettle();
    expect(find.textContaining('Video access unavailable'), findsOneWidget);
    expect(find.textContaining('No active consultation.'), findsOneWidget);
    // A video problem never blocks completing.
    await tapVisible(tester, 'Complete Consultation');
    await tester.tap(
      find.widgetWithText(FilledButton, 'Complete Consultation'),
    );
    await tester.pumpAndSettle();
    expect(queue.calls, ['completeCall']);
    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Simulated consultation completed'), findsOneWidget);
  });

  testWidgets('accessibility: sign-in and patient screens', (tester) async {
    await tester.pumpWidget(
      TeleQueueApp(
        accounts: accounts,
        queue: queue,
        priority: priority,
        video: video,
      ),
    );
    await tester.pumpAndSettle();
    await checkAccessible(tester);
    queue.marker.set('entry1');
    queue.entry.set(entryAt(2));
    await signIn(tester, 'patient');
    for (final tab in ['Home', 'Queue', 'Profile']) {
      await openTab(tester, tab);
      await checkAccessible(tester);
    }
  });

  testWidgets('accessibility: doctor and video screens', (tester) async {
    final session = await joinVideo(tester, 'doctor');
    session.show(VideoStatus.connected);
    await tester.pumpAndSettle();
    await checkAccessible(tester);
    await tapControl(tester, 'Leave Video');
    await tester.pumpAndSettle();
    await checkAccessible(tester);
  });

  testWidgets('accessibility: doctor home, reviews, history and analytics', (
    tester,
  ) async {
    queue.waiting.set([entryAt(1, request: 'r1')]);
    priority.setRequests({'r1': 'PENDING'});
    queue.completed.set([entryAt(1, state: 'COMPLETED')]);
    await signIn(tester, 'doctor', tab: 'Home');
    await checkAccessible(tester);
    await tapVisible(tester, 'Priority Review');
    await checkAccessible(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openTab(tester, 'History');
    expect(find.text('07 min 24 sec'), findsOneWidget);
    await checkAccessible(tester);
    await openTab(tester, 'Home');
    await tapVisible(tester, 'Analytics');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    // The saved Step 06 figures for S01.
    expect(find.text('3.35 min'), findsOneWidget);
    await checkAccessible(tester);
    await tapVisible(tester, 'Fixed-Average');
    expect(find.text('3.36 min'), findsOneWidget);
    await tapVisible(tester, 'Stable durations');
    await tester.tap(find.text('Cancellation').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Details');
    expect(
      find.textContaining('EMA MAE − Fixed MAE: -0.37 min'),
      findsOneWidget,
    );
    expect(
      find.textContaining('133 forecasts were not scored'),
      findsOneWidget,
    );
  });

  testWidgets('sign-in asks for missing details', (tester) async {
    await signIn(tester, '', password: '');
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('review progress shows the server times', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1, request: 'r1'));
    priority.request.set(
      PriorityRequest(
        status: 'REJECTED',
        requestedAt: DateTime(2026, 12, 22, 10, 15),
        decidedAt: DateTime(2026, 12, 22, 10, 20),
      ),
    );
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Rejected');
    expect(find.text('Decision'), findsOneWidget);
    expect(find.textContaining('10:15'), findsOneWidget);
    expect(find.textContaining('10:20'), findsOneWidget);
  });

  testWidgets('every button has the same corners', (tester) async {
    void check() {
      final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
      expect(buttons, findsWidgets);
      for (final element in buttons.evaluate()) {
        final shape = tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.byElementPredicate((e) => e == element),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .shape;
        expect(
          (shape! as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(cornerRadius),
        );
      }
    }

    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    check();
    await tapVisible(tester, 'Cancel Queue'); // the dialog's buttons too
    check();
    await tapVisible(tester, 'Stay');
    await openTab(tester, 'Profile');
    await tapVisible(tester, 'Sign Out');
    check();
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    queue.state.set(const DoctorState(activeEntryId: 'entry1'));
    await signIn(tester, 'doctor');
    check();
    await tapVisible(tester, 'Join Simulated Video');
    video.sessions.single.show(VideoStatus.connected);
    await tester.pumpAndSettle();
    check();
  });

  // An overflow fails the test by itself.
  for (final (name, size, scale) in [
    ('small phone with large text', const Size(320, 568), 2.0),
    ('landscape phone', const Size(844, 390), 1.0),
  ]) {
    testWidgets('every screen fits a $name', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      queue.marker.set('entry1');
      queue.entry.set(entryAt(1, request: 'r1'));
      queue.waiting.set([entryAt(1, request: 'r1'), entryAt(2)]);
      priority.setRequests({'r1': 'PENDING'});
      await signIn(tester, 'patient');
      for (final tab in ['Home', 'Queue', 'Profile']) {
        await openTab(tester, tab);
      }
      await openTab(tester, 'Home');
      await openDoctor(tester);
      await tapVisible(tester, 'Go to My Queue');
      await tapVisible(tester, 'Pending review');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openTab(tester, 'Profile');
      await tapVisible(tester, 'Sign Out');

      queue.entry.set(entryAt(1, state: 'IN_CALL'));
      queue.state.set(const DoctorState(activeEntryId: 'entry1'));
      await signIn(tester, 'doctor');
      await openTab(tester, 'Home');
      for (final tile in ['Priority Review', 'Analytics']) {
        await tapVisible(tester, tile);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      for (final tab in ['History', 'Profile', 'Queue']) {
        await openTab(tester, tab);
      }
      await tapVisible(tester, 'Complete Consultation');
      await tapVisible(tester, 'Not Yet');
      await tapVisible(tester, 'Join Simulated Video');
      final session = video.sessions.single;
      session.cameraOn = true;
      session.show(VideoStatus.connected);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Switch Camera'), findsOneWidget);
      session.show(VideoStatus.lost);
      await tester.pumpAndSettle();
      await tapControl(tester, 'Leave Video');
    });
  }
}
