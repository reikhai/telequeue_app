import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/cupertino.dart'
    show CupertinoActionSheet, CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telequeue_app/core/widgets/pulse_dot.dart';
import 'package:telequeue_app/app/telequeue_app.dart';
import 'package:telequeue_app/core/theme/app_theme.dart';
import 'package:telequeue_app/core/widgets/feedback_banner.dart';
import 'package:telequeue_app/core/widgets/queue_actions.dart';
import 'package:telequeue_app/features/auth/presentation/login_screen.dart';
import 'package:telequeue_app/features/patient/presentation/patient_shell.dart';
import 'package:telequeue_app/features/patient/queue_change_text.dart';
import 'package:telequeue_app/features/patient/presentation/wait_countdown.dart';
import 'package:telequeue_app/services/account_service.dart';
import 'package:telequeue_app/services/priority_service.dart';
import 'package:telequeue_app/services/queue_service.dart';
import 'package:telequeue_app/services/pdf_files.dart';
import 'package:telequeue_app/services/ringer.dart';
import 'package:telequeue_app/services/sample_mc_service.dart';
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

  /// Fails new readers until it is cleared, as Firestore does.
  Object? error;

  Stream<Live<T>> watch() async* {
    if (error case final error?) throw error;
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

  int reconnects = 0;
  @override
  Future<void> reconnect() async => reconnects++;

  Future<void> _call(String name) async {
    calls.add(name);
    if (failure != null) throw failure!;
  }

  @override
  Future<void> joinQueue() => _call('joinQueue');
  @override
  Future<void> cancelQueue() => _call('cancelQueue');
  @override
  Future<String> callNext() async {
    await _call('callNext');
    return 'entry1';
  }

  @override
  Future<void> completeCall() => _call('completeCall');
  // Counted apart from the actions people take.
  final lastSeen = Feed<DateTime?>(const Live(null));
  int reports = 0;
  int checks = 0;
  @override
  Future<void> reportDoctorPresent() async => reports++;
  @override
  Stream<Live<DateTime?>> doctorLastSeen() => lastSeen.watch();
  @override
  Future<void> checkDoctorPresence() async => checks++;
  @override
  Future<void> setOnline(bool isOnline) => _call('setOnline $isOnline');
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

class FakeSampleMc implements SampleMcService {
  final certificate = Feed<SampleMc?>(const Live(null));
  final mine = Feed<List<SampleMc>>(const Live([]));
  final calls = <String>[];
  QueueException? failure;

  @override
  Stream<Live<SampleMc?>> certificateOf(String entryId) => certificate.watch();
  @override
  Stream<Live<List<SampleMc>>> myCertificates(String uid) => mine.watch();

  @override
  Future<void> issue(
    String entryId, {
    required String reason,
    required DateTime leaveStart,
    required DateTime leaveEnd,
  }) async {
    calls.add('issue $entryId: $reason');
    if (failure != null) throw failure!;
  }

  @override
  Future<({String name, Uint8List bytes})> download(String entryId) async {
    calls.add('download $entryId');
    if (failure != null) throw failure!;
    return (name: 'SAMPLE.pdf', bytes: Uint8List(3));
  }
}

final sampleCertificate = SampleMc(
  entryId: 'entry1',
  certificateId: 'MC-DEMO-001',
  leaveStart: DateTime(2026, 12, 23),
  leaveEnd: DateTime(2026, 12, 24),
  issuedAt: DateTime(2026, 12, 23, 10, 15),
);

class FakeVideo implements VideoService {
  final sessions = <FakeSession>[];
  int marks = 0;
  QueueException? markFailure;

  @override
  Future<void> markConnected(String entryId) async {
    marks++;
    if (markFailure != null) throw markFailure!;
  }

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
  bool connected = false,
  DateTime? estimatedAt,
  QueueChange? change,
}) => QueueEntry(
  id: 'entry${arrival ?? position}',
  state: state,
  arrivalSequence: arrival ?? position,
  position: position,
  etaEmaMinutes: (position - 1) * 10,
  // Still to come, so the countdown stands at its full time.
  etaCalculatedAt: estimatedAt ?? DateTime(2099, 12, 22, 10, 30),
  joinedAt: DateTime(2026, 12, 22, 10, position),
  priorityRequestId: request,
  isApproved: approved,
  lastChange: change,
  callStartedAt: state == 'WAITING' ? null : DateTime(2026, 12, 22, 10),
  callEndedAt: state == 'COMPLETED' ? DateTime(2026, 12, 22, 10, 7, 24) : null,
  callConnectedAt: connected || state == 'COMPLETED'
      ? DateTime(2026, 12, 22, 10)
      : null,
  talkMinutes: state == 'COMPLETED' ? 7.4 : null,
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
  late FakeSampleMc sampleMc;
  setUp(() {
    // The incoming call's rings never stop, so pumpAndSettle would wait forever.
    final platform = TestWidgetsFlutterBinding.instance.platformDispatcher;
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    // A file loaded in one test cannot be awaited in the next.
    rootBundle.clear();
    accounts = FakeAccounts();
    queue = FakeQueue();
    priority = FakePriority();
    video = FakeVideo();
    sampleMc = FakeSampleMc();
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

  /// Issues the sample MC. Its progress keeps moving until the record arrives.
  Future<void> generateSampleMc(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Generate Sample MC PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Sample MC PDF'));
    await tester.pump();
    await tester.pump();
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
        sampleMc: sampleMc,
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
    expect(find.text('Could not load the account'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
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
    expect(find.text('Cancel Queue'), findsNothing);
    queue.entry.set(entryAt(2));
    queue.marker.set('entry2');
    await tester.pumpAndSettle();
    expect(find.text('Position 2'), findsOneWidget);
    expect(find.text('10\nmin'), findsOneWidget);
    await tester.tap(find.byTooltip('How this works'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last updated 10:30'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    // My Queue opened by itself, for the chosen doctor.
    expect(find.text('Dr. A'), findsOneWidget);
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
    expect(find.textContaining(RegExp(r'^\d+ min$')), findsOneWidget);
    for (final button in tester.widgetList<TextButton>(
      find.byType(TextButton),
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
    expect(find.text('30 min'), findsOneWidget);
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
    PulseDot dot() => tester.widget(find.byType(PulseDot));
    expect(find.text('3'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget);
    expect(dot().isLive, isTrue);
    const four = QueueSummary(waitingCount: 4, estimatedWaitMinutes: 40);
    queue.summary.set(four);
    await tester.pumpAndSettle();
    expect(find.text('4'), findsOneWidget);
    expect(find.text('40 min'), findsOneWidget);
    queue.summary.set(four, isLive: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(dot().isLive, isFalse);
    queue.summary.set(null); // no queue event yet
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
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
    expect(find.text('Cancel Queue'), findsOneWidget);
    expect(queue.calls, isEmpty);
  });

  testWidgets('cancelling needs confirmation', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Cancel Queue');
    // From the bottom of the screen, not a pop-up in the middle.
    expect(find.byType(Dialog), findsNothing);
    expect(
      tester.getBottomLeft(find.byType(CupertinoActionSheet)).dy,
      tester.getBottomLeft(find.byType(MaterialApp)).dy,
    );
    await checkAccessible(tester);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(queue.calls, isEmpty);
    // Tapping outside means no too.
    await tapVisible(tester, 'Cancel Queue');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsNothing);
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
    await tapVisible(tester, 'Not Now');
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
          sampleMc: sampleMc,
          onSignOut: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Loading the queue...'), findsOneWidget);
    await tester.tap(find.text('Queue'));
    await tester.pump();
    expect(find.text('Loading the queue...'), findsOneWidget);
    expect(find.text('Join Queue'), findsNothing);
  });

  Future<void> goBack(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  /// Taps an icon-only video control.
  Future<void> tapControl(WidgetTester tester, String name) async {
    await tester.tap(find.byTooltip(name));
    await tester.pumpAndSettle();
  }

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
    // A refused call opens nothing.
    queue.failure = const QueueException('The queue is empty.');
    await tapVisible(tester, 'Call Next');
    expect(find.text('The queue is empty.'), findsOneWidget);
    expect(video.sessions, isEmpty);
    queue
      ..failure = null
      ..calls.clear();
    // Calling goes straight to the video, for the entry the server chose.
    await tapVisible(tester, 'Call Next');
    expect(video.sessions.single.entryId, 'entry1');
    expect(find.text('Consultation'), findsOneWidget);

    queue.state.set(const DoctorState(activeEntryId: 'entry4'));
    await goBack(tester);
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
    expect(find.textContaining('P004'), findsOneWidget);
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
    expect(find.text('Position 2'), findsOneWidget);
    expect(find.text('10\nmin'), findsOneWidget);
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
    expect(find.text("You're next"), findsOneWidget);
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
    // Back in My Queue, not on the request page.
    await tapVisible(tester, 'Not Now');
    expect(find.text('Submit Request'), findsNothing);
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
    expect(find.textContaining('Position 2 · '), findsOneWidget);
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
    expect(find.textContaining('Position 1 · '), findsOneWidget);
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
    expect(find.text('Position 2'), findsOneWidget);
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
    expect(find.text('20\nmin'), findsOneWidget);
    await tester.tap(find.byTooltip('How this works'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last updated 10:30'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    // ETA-16
    queue.entry.set(entryAt(3), isLive: false);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsOneWidget);
  });

  testWidgets('the wait counts down, restarts, and ends in words', (
    tester,
  ) async {
    DateTime ago(int seconds) =>
        DateTime.now().subtract(Duration(seconds: seconds));
    String shown() => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(WaitCountdown),
            matching: find.byType(Text),
          ),
        )
        .spoken;
    double ring() => tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .value!;
    queue.marker.set('entry3');
    queue.entry.set(entryAt(3, estimatedAt: ago(90)));
    await signIn(tester, 'patient');
    // 18:30 left of 20 minutes: a part of a minute counts as a whole one.
    expect(shown(), 'about 19 min');
    expect(find.text('19\nmin'), findsOneWidget);
    expect(find.textContaining('≈'), findsNothing);
    final first = ring();
    expect(first, closeTo(18.5 / 20, 0.01));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(ring(), lessThan(first));

    // The server's next estimate starts it again.
    queue.entry.set(entryAt(2));
    await tester.pumpAndSettle();
    expect(shown(), 'about 10 min');
    expect(ring(), 1);
    // The last minute never reads as zero.
    queue.entry.set(entryAt(2, estimatedAt: ago(570)));
    await tester.pumpAndSettle();
    expect(shown(), 'about 1 min');
    // A saved estimate stands still, with an empty ring.
    queue.entry.set(entryAt(2, estimatedAt: ago(90)), isLive: false);
    await tester.pumpAndSettle();
    expect(shown(), 'about 10 min');
    expect(ring(), 0);
    // Time is up, but the doctor has not called.
    queue.entry.set(entryAt(2, estimatedAt: ago(3600)));
    await tester.pumpAndSettle();
    expect(shown(), 'Longer than expected');
    queue.entry.set(entryAt(1));
    await tester.pumpAndSettle();
    expect(shown(), "You're next");
    // Over an hour.
    queue.entry.set(entryAt(8));
    await tester.pumpAndSettle();
    expect(shown(), 'about 70 min');
  });

  testWidgets('the doctor queue shows one estimate and no model values', (
    tester,
  ) async {
    queue.waiting.set([entryAt(1), entryAt(2)]);
    await signIn(tester, 'doctor');
    expect(find.text('10 min'), findsOneWidget);
    expect(find.textContaining('Prediction'), findsNothing);
    expect(find.textContaining('EMA'), findsNothing);
  });

  testWidgets('patient home: steps before joining, then the place in line', (
    tester,
  ) async {
    await signIn(tester, 'patient', tab: 'Home');
    await checkAccessible(tester);
    expect(find.text('How it works'), findsOneWidget);
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2));
    await tester.pumpAndSettle();
    expect(find.text('How it works'), findsNothing);
    expect(find.text('10 min'), findsOneWidget);
    await tapVisible(tester, 'Position 2');
    expect(find.text('Cancel Queue'), findsOneWidget);
  });

  Future<FakeSession> joinVideo(WidgetTester tester, String role) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    queue.state.set(const DoctorState(activeEntryId: 'entry1'));
    await signIn(tester, role);
    await tapVisible(
      tester,
      role == 'patient' ? 'Join Video' : 'Join Simulated Video',
    );
    return video.sessions.single;
  }

  testWidgets('only a called patient can join the video', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    expect(find.text('Join Simulated Video'), findsNothing);
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('Incoming video call'), findsOneWidget);
    await checkAccessible(tester);
    // Without a connection the call is neither joined nor thought over.
    queue.entry.set(entryAt(1, state: 'IN_CALL'), isLive: false);
    await tester.pumpAndSettle();
    expect(find.text('Reconnecting...'), findsOneWidget);
    expect(isEnabled(tester, 'Join Video'), isFalse);
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    // Not Now only hides it. It does not ring again for the same call.
    await tapVisible(tester, 'Not Now');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('Incoming video call'), findsNothing);
    expect(find.text('Doctor called you'), findsOneWidget);
    expect(queue.calls, isEmpty);
    await tapVisible(tester, 'Join Simulated Video');
    expect(video.sessions.single.entryId, 'entry1');
  });

  testWidgets('a call appears over any page and closes an open question', (
    tester,
  ) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    await tapVisible(tester, 'Cancel Queue');
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('Incoming video call'), findsOneWidget);
    // The doctor ends it before the patient answers.
    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Incoming video call'), findsNothing);
    expect(find.text('Leave the queue?'), findsNothing);
    expect(find.text('Simulated consultation completed'), findsOneWidget);

    // The next call rings too, also from another page.
    queue.marker.set('entry2');
    queue.entry.set(entryAt(1, arrival: 2));
    await tester.pumpAndSettle();
    await openTab(tester, 'Home');
    await openDoctor(tester);
    queue.entry.set(entryAt(1, arrival: 2, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Join Video');
    expect(video.sessions.single.entryId, 'entry2');
    await goBack(tester);
    expect(find.text('Doctor called you'), findsOneWidget);
    expect(find.text('Incoming video call'), findsNothing);
  });

  testWidgets('a call rings until it is answered, hidden, over or too long', (
    tester,
  ) async {
    final sent = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      Ringer.channel,
      (call) async => sent.add(call.method),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        Ringer.channel,
        null,
      ),
    );
    await signIn(tester, 'patient');
    expect(sent, isEmpty);
    Future<void> ring(int number) async {
      sent.clear();
      queue.marker.set('entry$number');
      queue.entry.set(entryAt(1, arrival: number, state: 'IN_CALL'));
      await tester.pumpAndSettle();
      expect(sent, ['start']);
    }

    await ring(1);
    await tester.tap(find.text('Not Now'));
    await tester.pump();
    expect(sent, ['start', 'stop']); // before the page has closed
    await tester.pumpAndSettle();
    await ring(2);
    queue.entry.set(entryAt(1, arrival: 2, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(sent, contains('stop'));
    await ring(3);
    await tester.pump(const Duration(minutes: 1));
    expect(sent, ['start', 'stop']);
    expect(find.text('Incoming video call'), findsOneWidget);
    await ring(4);
    await tester.tap(find.text('Join Video'));
    await tester.pump();
    expect(sent.last, 'stop');
    await tester.pumpAndSettle();
    expect(video.sessions.single.entryId, 'entry4');
  });

  testWidgets('after Not Now a banner stays on every tab', (tester) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient', tab: 'Home');
    expect(find.text('Dr. A is waiting'), findsNothing);
    await openDoctor(tester);
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Not Now');
    for (final tab in ['Home', 'Profile', 'Queue']) {
      await openTab(tester, tab);
      expect(find.text('Dr. A is waiting'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Join')).dy, lessThan(60));
      await checkAccessible(tester);
    }
    queue.entry.set(entryAt(1, state: 'IN_CALL'), isLive: false);
    await tester.pumpAndSettle();
    expect(isEnabled(tester, 'Join'), isFalse);
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Join');
    expect(video.sessions.single.entryId, 'entry1');
    await goBack(tester);
    expect(find.text('Dr. A is waiting'), findsOneWidget);
    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Dr. A is waiting'), findsNothing);
  });

  testWidgets('the clock starts only when both are connected', (tester) async {
    video.markFailure = const QueueException('Not both connected yet.');
    final session = await joinVideo(tester, 'doctor');
    final clock = find.textContaining(RegExp(r'^\d{2,}:\d\d:\d\d$'));
    session.show(VideoStatus.connected);
    await tester.pump(const Duration(seconds: 5));
    expect(video.marks, 0); // alone
    expect(clock, findsNothing);
    session.show(VideoStatus.connected, other: true);
    await tester.pump();
    expect(video.marks, 1);
    expect(clock, findsNothing); // the server has not agreed yet
    video.markFailure = null;
    await tester.pump(const Duration(seconds: 2));
    expect(video.marks, 2);
    queue.entry.set(entryAt(1, state: 'IN_CALL', connected: true));
    await tester.pumpAndSettle();
    expect(clock, findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(video.marks, 2); // settled
    expect(find.text('Not both connected yet.'), findsNothing);
  });

  testWidgets('a call that never connected shows no length', (tester) async {
    queue.completed.set([
      QueueEntry(
        id: 'e',
        state: 'COMPLETED',
        arrivalSequence: 9,
        callEndedAt: DateTime(2026, 12, 22, 10),
      ),
    ]);
    await signIn(tester, 'doctor', tab: 'History');
    expect(find.text('Not connected'), findsOneWidget);
  });

  testWidgets('the incoming call rings move, and stop with the page', (
    tester,
  ) async {
    queue.marker.set('entry1');
    queue.entry.set(entryAt(1));
    await signIn(tester, 'patient');
    expect(tester.hasRunningAnimations, isFalse); // motion is reduced
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    await tester.pump(); // the update arrives
    await tester.pump(); // the page opens
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Incoming video call'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.tap(find.text('Not Now'));
    await tester.pumpAndSettle();
    expect(find.text('Doctor called you'), findsOneWidget);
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

  testWidgets('VID-T08/T09: losing video or going back does not end the call', (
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
    await goBack(tester);
    expect(session.left, isTrue);
    expect(queue.calls, isEmpty);
    expect(find.text('In call'), findsOneWidget);
    expect(find.text('With P001'), findsOneWidget);
    expect(find.text('Join Simulated Video'), findsOneWidget);
  });

  for (final role in ['patient', 'doctor']) {
    testWidgets('hanging up completes the consultation: $role', (tester) async {
      final session = await joinVideo(tester, role);
      session.show(VideoStatus.connected, other: true);
      await tester.pumpAndSettle();
      // A refusal is explained, and the call goes on.
      queue.failure = const QueueException('Try later.');
      await tapControl(tester, 'Hang Up');
      expect(find.text('Try later.'), findsOneWidget);
      expect(session.left, isFalse);
      queue
        ..failure = null
        ..calls.clear();
      await tester.tap(find.byTooltip('Hang Up'));
      await tester.pump();
      expect(find.text('Ending the consultation...'), findsOneWidget);
      await tester.tap(find.byTooltip('Hang Up')); // a second tap does nothing
      await tester.pump();
      expect(queue.calls, ['completeCall']);
      queue.entry.set(entryAt(1, state: 'COMPLETED'));
      await tester.pumpAndSettle();
      expect(find.text('Simulated consultation completed'), findsOneWidget);
      expect(find.text('Return to Queue'), findsOneWidget);
      expect(session.left, isTrue);
    });
  }

  testWidgets('doctor completes from the video screen', (tester) async {
    final session = await joinVideo(tester, 'doctor');
    session.show(VideoStatus.failed, error: 'No active consultation.');
    await tester.pumpAndSettle();
    expect(find.textContaining('Video access unavailable'), findsOneWidget);
    expect(find.textContaining('No active consultation.'), findsOneWidget);
    // A refused completion is explained, and the call goes on.
    queue.failure = const QueueException('Try later.');
    await tapVisible(tester, 'Complete Consultation');
    expect(find.text('Try later.'), findsOneWidget);
    expect(session.left, isFalse);
    // A video problem never blocks completing. One tap is enough.
    queue
      ..failure = null
      ..calls.clear();
    await tester.ensureVisible(find.text('Complete Consultation'));
    await tester.tap(find.text('Complete Consultation'));
    await tester.pump();
    expect(find.text('Please wait...'), findsOneWidget);
    expect(queue.calls, ['completeCall']);
    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    expect(find.text('Simulated consultation completed'), findsOneWidget);
    expect(find.text('Not Yet'), findsNothing);
    expect(find.text('07 min 24 sec'), findsOneWidget);
    expect(session.left, isTrue);
    queue.state.set(const DoctorState());
    await tapVisible(tester, 'Return to Queue');
    expect(find.text('Call Next'), findsOneWidget);
  });

  testWidgets('accessibility: sign-in and patient screens', (tester) async {
    await tester.pumpWidget(
      TeleQueueApp(
        accounts: accounts,
        queue: queue,
        priority: priority,
        video: video,
        sampleMc: sampleMc,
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
    await goBack(tester);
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

  testWidgets('MC-T01/T04/T05/T06: the doctor issues a sample MC once', (
    tester,
  ) async {
    queue.completed.set([entryAt(1, state: 'COMPLETED')]);
    await signIn(tester, 'doctor', tab: 'History');
    await tapVisible(tester, 'P001');
    expect(find.text(sampleNotice), findsOneWidget);
    expect(find.text('Consultation entry1'), findsOneWidget);
    await checkAccessible(tester);

    const button = 'Generate Sample MC PDF';
    await tapVisible(tester, button);
    expect(find.text('Enter a demo reason.'), findsOneWidget);
    final reason = find.byType(TextFormField);
    await tester.enterText(reason, '   ');
    await tapVisible(tester, button);
    expect(find.text('Enter a demo reason.'), findsOneWidget);
    await tester.enterText(reason, ' abcd ');
    await tester.pumpAndSettle();
    expect(find.text('Use at least 5 characters.'), findsOneWidget);
    await tester.enterText(reason, '测试样本原因');
    await tester.pumpAndSettle();
    expect(find.textContaining('Use English letters'), findsOneWidget);
    await tester.enterText(reason, 'x' * 250);
    await tester.pumpAndSettle();
    expect(find.text('200/200'), findsOneWidget);
    expect(sampleMc.calls, isEmpty);

    await tester.enterText(reason, ' FYP demonstration reason ');
    await generateSampleMc(tester);
    expect(sampleMc.calls, ['issue entry1: FYP demonstration reason']);
    // Accepted, so it cannot be sent again while the record is on its way.
    expect(find.text('Sample MC created'), findsNothing);
    expect(isEnabled(tester, 'Generating...'), isFalse);
    sampleMc.certificate.set(sampleCertificate);
    await tester.pumpAndSettle();
    expect(find.text('Sample MC created'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await checkAccessible(tester);
    // Nothing here touches the queue or the call.
    expect(queue.calls, isEmpty);
  });

  testWidgets('MC-T13: a failed issue keeps the text and can be retried', (
    tester,
  ) async {
    queue.completed.set([entryAt(1, state: 'COMPLETED')]);
    sampleMc.failure = const QueueException('Could not reach the server.');
    await signIn(tester, 'doctor', tab: 'History');
    await tapVisible(tester, 'P001');
    await tester.enterText(find.byType(TextFormField), 'Demo reason');
    await tapVisible(tester, 'Generate Sample MC PDF');
    expect(find.text('Could not reach the server.'), findsOneWidget);
    expect(find.text('Sample MC created'), findsNothing);
    // Offline there is no form, and the text is still there afterwards.
    sampleMc.certificate.set(null, isLive: false);
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextFormField), findsNothing);
    sampleMc.certificate.set(null);
    await tester.pumpAndSettle();
    expect(find.text('Demo reason'), findsOneWidget);
    sampleMc.failure = null;
    await generateSampleMc(tester);
    expect(sampleMc.calls, hasLength(2));
    expect(find.text('Could not reach the server.'), findsNothing);
  });

  testWidgets('sample MC dates: the end never comes before the start', (
    tester,
  ) async {
    queue.completed.set([entryAt(1, state: 'COMPLETED')]);
    await signIn(tester, 'doctor', tab: 'History');
    await tapVisible(tester, 'P001');
    final fields = find.byIcon(Icons.calendar_today_outlined);
    await tester.ensureVisible(fields.first);
    await tester.tap(fields.first);
    await tester.pumpAndSettle();
    // Closed without Done, nothing changes.
    final today = DateUtils.dateOnly(DateTime.now());
    final later = DateUtils.addDaysToDate(today, 40);
    void turnTo(DateTime day) => tester
        .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
        .onDateTimeChanged(day);
    String shown(DateTime day) =>
        const DefaultMaterialLocalizations().formatCompactDate(day);
    turnTo(later);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(shown(today)), findsNWidgets(2));

    await tester.tap(fields.first);
    await tester.pumpAndSettle();
    turnTo(later);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    // Both fields show the new date.
    expect(find.text(shown(later)), findsNWidgets(2));
    await tester.tap(fields.last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .minimumDate,
      later,
    );
  });

  testWidgets('a sample MC is offered only after completion', (tester) async {
    queue.entry.set(entryAt(1, state: 'IN_CALL'));
    queue.state.set(const DoctorState(activeEntryId: 'entry1'));
    await signIn(tester, 'doctor');
    await tapVisible(tester, 'Complete Consultation');
    expect(find.text('Issue Sample MC'), findsNothing);
    queue.entry.set(entryAt(1, state: 'COMPLETED'));
    await tester.pumpAndSettle();
    await tapVisible(tester, 'Issue Sample MC');
    expect(find.text('Reason (Demo Only)'), findsOneWidget);
  });

  testWidgets('MC-T07: the patient views and downloads their sample MC', (
    tester,
  ) async {
    final sent = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PdfFiles.channel, (call) async {
      sent.add('${call.method} ${(call.arguments as Map)['name']}');
      return call.method == 'save' ? true : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(PdfFiles.channel, null),
    );
    await signIn(tester, 'patient', tab: 'Home');
    await tapVisible(tester, 'My Sample Certificates');
    expect(find.text('No sample certificates available yet.'), findsOneWidget);
    await checkAccessible(tester);
    sampleMc.mine.set([sampleCertificate]);
    await tester.pumpAndSettle();
    expect(find.text(sampleNotice), findsOneWidget);
    await checkAccessible(tester);
    await tapVisible(tester, 'View PDF');
    await tapVisible(tester, 'Download PDF');
    expect(sampleMc.calls, ['download entry1', 'download entry1']);
    expect(sent, ['view SAMPLE.pdf', 'save SAMPLE.pdf']);
    expect(find.text('PDF saved.'), findsOneWidget);

    sampleMc.failure = const QueueException('Not available to you.');
    await tapVisible(tester, 'View PDF');
    expect(find.text('Not available to you.'), findsOneWidget);
    expect(sent, hasLength(2));
    sampleMc.mine.set([sampleCertificate], isLive: false);
    await tester.pumpAndSettle();
    expect(isEnabled(tester, 'View PDF'), isFalse);
    expect(isEnabled(tester, 'Download PDF'), isFalse);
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

  testWidgets('DS-T08: the doctor changes status from a bottom sheet', (
    tester,
  ) async {
    queue.waiting.set([entryAt(1)]);
    await signIn(tester, 'doctor', tab: 'Home');
    await tapVisible(tester, 'Online');
    expect(find.text('Go offline?'), findsOneWidget);
    await tapVisible(tester, 'Stay Online');
    expect(queue.calls, isEmpty);
    await tapVisible(tester, 'Online');
    await tapVisible(tester, 'Go Offline');
    expect(queue.calls, ['setOnline false']);
    // Only the server's answer changes the screen.
    expect(find.text('Online'), findsOneWidget);
    queue.state.set(const DoctorState(isOnline: false));
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    await checkAccessible(tester);
    await openTab(tester, 'Queue');
    expect(isEnabled(tester, 'Call Next'), isFalse);
    expect(find.text('Paused'), findsOneWidget);
    await checkAccessible(tester);
    await openTab(tester, 'Home');
    await tapVisible(tester, 'Offline');
    await tapVisible(tester, 'Go Online');
    expect(queue.calls.last, 'setOnline true');
  });

  testWidgets('DS-T09: no status change during a call, and errors are shown', (
    tester,
  ) async {
    queue.state.set(const DoctorState(activeEntryId: 'entry1'));
    await signIn(tester, 'doctor', tab: 'Home');
    await tapVisible(tester, 'Online');
    expect(find.text('You are in a call'), findsOneWidget);
    await tapVisible(tester, 'Close');
    queue.state.set(const DoctorState());
    await tester.pumpAndSettle();
    queue.failure = const QueueException('Refused.');
    await tapVisible(tester, 'Online');
    await tapVisible(tester, 'Go Offline');
    expect(find.text('Refused.'), findsOneWidget);
  });

  testWidgets('DS-T10: patients cannot join an offline doctor', (tester) async {
    queue.summary.set(const QueueSummary(waitingCount: 2, isOnline: false));
    await signIn(tester, 'patient', tab: 'Home');
    await tapVisible(tester, 'General Practitioner');
    expect(find.text('Offline'), findsOneWidget);
    await checkAccessible(tester);
    await tapVisible(tester, 'Dr. A — Demo Doctor');
    expect(isEnabled(tester, 'Join Queue'), isFalse);
    await checkAccessible(tester);
    queue.summary.set(const QueueSummary(waitingCount: 2));
    await tester.pumpAndSettle();
    expect(isEnabled(tester, 'Join Queue'), isTrue);
  });

  testWidgets('DS-T11: a waiting patient sees a pause and can still leave', (
    tester,
  ) async {
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2));
    queue.summary.set(const QueueSummary(waitingCount: 2, isOnline: false));
    await signIn(tester, 'patient');
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Doctor offline'), findsOneWidget);
    expect(isEnabled(tester, 'Cancel Queue'), isTrue);
    await checkAccessible(tester);
    await openTab(tester, 'Home');
    expect(find.text('Doctor offline'), findsOneWidget);
    queue.summary.set(const QueueSummary(waitingCount: 2));
    await openTab(tester, 'Queue');
    expect(find.text('Paused'), findsNothing);
  });

  testWidgets('DS-T17: the doctor app reports only while it is open', (
    tester,
  ) async {
    await signIn(tester, 'doctor');
    final start = queue.reports;
    expect(start, greaterThan(0));
    await tester.pump(const Duration(seconds: 15));
    expect(queue.reports, start + 1);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(minutes: 1));
    expect(queue.reports, start + 1);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(queue.reports, start + 2); // at once
    await openTab(tester, 'Profile');
    await tapVisible(tester, 'Sign Out');
    final end = queue.reports;
    await tester.pump(const Duration(minutes: 1));
    expect(queue.reports, end);
  });

  testWidgets('DS-T18: a patient app asks the server when reports stop', (
    tester,
  ) async {
    await signIn(tester, 'patient');
    await tester.pump(const Duration(minutes: 2));
    expect(queue.checks, 0); // no doctor app has ever reported
    queue.lastSeen.set(DateTime(2026, 12, 30, 10));
    await tester.pump();
    expect(queue.checks, 1); // the first report seen may be old
    await tester.pump(const Duration(seconds: 40));
    queue.lastSeen.set(DateTime(2026, 12, 30, 10, 0, 15));
    await tester.pump(const Duration(seconds: 40));
    expect(queue.checks, 1);
    await tester.pump(const Duration(seconds: 10));
    expect(queue.checks, 2);
    await tester.pump(const Duration(seconds: 15));
    expect(queue.checks, 3);
    queue.summary.set(const QueueSummary(waitingCount: 0, isOnline: false));
    await tester.pump(const Duration(minutes: 1));
    expect(queue.checks, 3); // already known
  });

  testWidgets('QA-T01: patients ahead, live and in words', (tester) async {
    queue.marker.set('entry9');
    queue.entry.set(entryAt(3, arrival: 9));
    await signIn(tester, 'patient', tab: 'Home');
    expect(
      find.bySemanticsLabel(RegExp('2 patients ahead of you')),
      findsOneWidget,
    );
    await openTab(tester, 'Queue');
    expect(
      find.bySemanticsLabel(RegExp('2 patients ahead of you')),
      findsOneWidget,
    );
    expect(find.text('Position 3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsNothing); // that one is You
    expect(find.text('You'), findsOneWidget);
    await checkAccessible(tester);

    queue.entry.set(entryAt(2, arrival: 9));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('1 patient ahead of you')),
      findsOneWidget,
    );
    queue.entry.set(entryAt(1, arrival: 9));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('No one ahead of you')),
      findsOneWidget,
    );
  });

  testWidgets('QA-T02: a long line ends in a count and fits a small phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    queue.marker.set('entry1');
    queue.entry.set(entryAt(4, arrival: 1));
    await signIn(tester, 'patient');
    expect(find.text('3'), findsOneWidget);
    expect(find.text('more'), findsNothing);
    queue.entry.set(entryAt(30, arrival: 1));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('29 patients ahead of you')),
      findsOneWidget,
    );
    expect(find.text('+27'), findsOneWidget);
    await checkAccessible(tester);
  });

  QueueChange change(int sequence, String reason, int places, double wait) =>
      QueueChange(
        reason: reason,
        placesMoved: places,
        waitChangeMinutes: wait,
        eventSequence: sequence,
      );

  test('QC-T06: every change in words', () {
    final overtaken = change(1, 'PRIORITY_APPROVED', -1, 10);
    expect(overtaken.title, 'You moved back 1 place');
    expect(overtaken.summary, '+10 min · Another patient has priority');
    final called = change(2, 'PATIENT_CALLED', 1, 0.01);
    expect(called.title, 'You moved up 1 place');
    expect(called.summary, 'Next patient called');
    final own = change(3, 'OWN_PRIORITY_APPROVED', 2, -20);
    expect(own.title, 'You moved up 2 places');
    expect(change(4, 'OWN_PRIORITY_APPROVED', 0, 0).isBetter, isTrue);
    final length = change(5, 'CALL_LENGTH', 0, -8);
    expect(length.title, 'Your wait is shorter');
    expect(length.summary, '−8 min · Last call was shorter');
  });

  testWidgets('QC-T07: a banner over any page, and a reason that stays', (
    tester,
  ) async {
    queue.marker.set('entry9');
    final old = change(4, 'PATIENT_LEFT', 1, -10);
    queue.entry.set(entryAt(3, arrival: 9, change: old));
    await signIn(tester, 'patient', tab: 'Home');
    expect(find.text('You moved up 1 place'), findsNothing); // old news
    await tapVisible(tester, 'Emergency Help');

    final news = change(7, 'PRIORITY_APPROVED', -1, 10);
    queue.entry.set(entryAt(4, arrival: 9, change: news));
    await tester.pumpAndSettle();
    expect(find.text('You moved back 1 place'), findsOneWidget);
    await checkAccessible(tester);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('You moved back 1 place'), findsNothing);
    // The same change arriving again is not news.
    queue.entry.set(entryAt(4, arrival: 9, change: news));
    await tester.pumpAndSettle();
    expect(find.text('You moved back 1 place'), findsNothing);

    final next = change(8, 'PATIENT_LEFT', 1, -10);
    queue.entry.set(entryAt(3, arrival: 9, change: next));
    await tester.pumpAndSettle();
    await tester.tap(find.text('You moved up 1 place')); // opens My Queue
    await tester.pumpAndSettle();
    expect(find.text('You moved up 1 place'), findsNothing);
    expect(find.text('Position 3'), findsOneWidget);
    expect(find.text(next.summary), findsOneWidget);
    await checkAccessible(tester);
  });

  testWidgets('QC-T08: a call replaces the banner; swiping up closes it', (
    tester,
  ) async {
    queue.marker.set('entry9');
    queue.entry.set(entryAt(3, arrival: 9));
    await signIn(tester, 'patient');
    queue.entry.set(
      entryAt(2, arrival: 9, change: change(5, 'PATIENT_CALLED', 1, 0)),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.text('You moved up 1 place'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.text('You moved up 1 place'), findsNothing);
    queue.entry.set(
      entryAt(1, arrival: 9, change: change(6, 'PATIENT_LEFT', 1, -10)),
    );
    await tester.pumpAndSettle();
    expect(find.text('You moved up 1 place'), findsOneWidget);
    queue.entry.set(entryAt(1, arrival: 9, state: 'IN_CALL'));
    await tester.pumpAndSettle();
    expect(find.text('You moved up 1 place'), findsNothing);
    expect(find.text('Incoming video call'), findsOneWidget);
  });

  testWidgets('RT-T01: a failed load can be tried again: patient', (
    tester,
  ) async {
    queue.marker
      ..set('entry2')
      ..error = Exception('no');
    queue.entry.set(entryAt(2));
    await signIn(tester, 'patient');
    expect(find.text('Could not load the queue'), findsOneWidget);
    await checkAccessible(tester);
    await tester.tap(find.text('Try Again'));
    await tester.pump();
    expect(find.text('Trying...'), findsOneWidget);
    expect(queue.reconnects, 1);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Still could not load the queue'), findsOneWidget);
    queue.marker.error = null;
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();
    expect(find.text('Position 2'), findsOneWidget);
    expect(queue.calls, isEmpty); // nothing is done again, only read
  });

  testWidgets('RT-T02: a failed load can be tried again: doctor', (
    tester,
  ) async {
    queue.waiting
      ..set([entryAt(1)])
      ..error = Exception('no');
    queue.completed.error = Exception('no');
    await signIn(tester, 'doctor');
    await openTab(tester, 'History');
    expect(find.text('Could not load the queue'), findsOneWidget);
    queue.completed.error = null;
    await tapVisible(tester, 'Try Again');
    expect(find.text('No completed consultations yet.'), findsOneWidget);
    await openTab(tester, 'Queue');
    queue.waiting.error = null;
    await tapVisible(tester, 'Try Again');
    expect(find.text('P001'), findsOneWidget);
    expect(queue.calls, isEmpty);
  });

  testWidgets('RT-T03: Retry on a lost connection', (tester) async {
    queue.marker.set('entry2');
    queue.entry.set(entryAt(2));
    await signIn(tester, 'patient');
    queue.entry.set(entryAt(2), isLive: false);
    await tester.pumpAndSettle();
    expect(find.text('May be out of date'), findsOneWidget);
    await checkAccessible(tester);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Trying...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Still no connection'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(queue.reconnects, 2);
    queue.entry.set(entryAt(2));
    await tester.pumpAndSettle();
    expect(find.byType(OfflineNotice), findsNothing);
  });

  testWidgets('RT-T04: loading for too long offers to try again', (
    tester,
  ) async {
    queue.marker.set(null, isLive: false);
    await signIn(tester, 'patient', tab: 'Profile');
    await tester.tap(find.text('Queue'));
    await tester.pump();
    expect(find.text('Loading the queue...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('Try Again'), findsOneWidget);
    queue.marker.set(null); // it still arrives by itself
    await tester.pumpAndSettle();
    expect(find.text('No active queue'), findsOneWidget);
  });

  testWidgets('RT-T05: an unread role can be tried again', (tester) async {
    accounts.roleReadFails = true;
    await signIn(tester, 'patient');
    expect(find.text('Could not load the account'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    accounts.roleReadFails = false;
    await tapVisible(tester, 'Try Again');
    expect(find.byType(NavigationBar), findsOneWidget);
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
      sampleMc
        ..mine.set([sampleCertificate])
        ..failure = const QueueException('Could not reach the server.');
      await tapVisible(tester, 'My Sample Certificates');
      await tapVisible(tester, 'Download PDF');
      sampleMc.failure = null;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openDoctor(tester);
      await tapVisible(tester, 'Go to My Queue');
      await tapVisible(tester, 'Pending review');
      await tester.pageBack();
      await tester.pumpAndSettle();
      queue.entry.set(entryAt(1, state: 'IN_CALL'));
      await tester.pumpAndSettle();
      expect(find.text('Join Video'), findsOneWidget);
      await tapVisible(tester, 'Not Now');
      await openTab(tester, 'Profile');
      await tapVisible(tester, 'Sign Out');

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
      queue.completed.set([entryAt(1, state: 'COMPLETED')]);
      await openTab(tester, 'History');
      await tapVisible(tester, 'P001');
      await tapVisible(tester, 'Generate Sample MC PDF');
      await tester.enterText(find.byType(TextFormField), 'W' * 200);
      await generateSampleMc(tester);
      sampleMc.certificate.set(sampleCertificate);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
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
      await goBack(tester);
    });
  }
}

extension on Text {
  /// What a screen reader says.
  String get spoken => semanticsLabel ?? data!;
}
