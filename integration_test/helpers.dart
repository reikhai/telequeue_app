// Shared by the device tests. Everything here talks to the LOCAL emulators.
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telequeue_app/app/telequeue_app.dart';
import 'package:telequeue_app/emulators.dart';
import 'package:telequeue_app/firebase_options.dart';
import 'package:telequeue_app/services/account_service.dart';
import 'package:telequeue_app/services/priority_service.dart';
import 'package:telequeue_app/services/queue_service.dart';
import 'package:telequeue_app/services/sample_mc_service.dart';
import 'package:telequeue_app/services/video_service.dart';

const password = 'local-emulator-only';
final host = Platform.isAndroid ? '10.0.2.2' : 'localhost';
final project = DefaultFirebaseOptions.currentPlatform.projectId;
final documents = 'v1/projects/$project/databases/(default)/documents';

/// Makes each test's email addresses unique.
var run = 0;

Future<Map<String, dynamic>> send(
  String method,
  String url, {
  Object? body,
  String? token = 'owner',
}) async {
  final request = await HttpClient().openUrl(method, Uri.parse(url));
  request.headers.contentType = ContentType.json;
  if (token != null) request.headers.set('authorization', 'Bearer $token');
  if (body != null) request.write(jsonEncode(body));
  final response = await request.close();
  final text = await response.transform(utf8.decoder).join();
  if (response.statusCode != 200) throw StateError('$method $url: $text');
  return jsonDecode(text) as Map<String, dynamic>;
}

/// Like [send], for setup writes that are safe to repeat. The Firestore emulator
/// sometimes answers the first writes after an app closes with CANCELLED or
/// UNKNOWN.
Future<void> setUpSend(String method, String url, {Object? body}) async {
  for (var attempt = 1; ; attempt++) {
    try {
      await send(method, url, body: body);
      return;
    } on StateError catch (e) {
      final canRetry = e.message.contains(RegExp('CANCELLED|UNKNOWN'));
      if (attempt == 5 || !canRetry) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }
}

/// Creates an account and returns its ID token.
Future<String> createUser(String name, String role) async {
  final user = await send(
    'POST',
    'http://$host:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=x',
    token: null, // an administrator call would not return an ID token
    body: {
      'email': email(name),
      'password': password,
      'returnSecureToken': true,
    },
  );
  await send(
    'PATCH',
    'http://$host:8080/$documents/users/${user['localId']}',
    body: {
      'fields': {
        'role': {'stringValue': role},
        'displayName': {'stringValue': name},
      },
    },
  );
  return user['idToken'] as String;
}

String email(String name) =>
    '${name.replaceAll(' ', '.').toLowerCase()}.$run@example.test';

/// Calls a function as another user, as if from a second phone.
Future<Map<String, dynamic>> callAs(
  String token,
  String name, [
  Map<String, Object> data = const {},
]) => send(
  'POST',
  'http://$host:5001/$project/asia-southeast1/$name',
  token: token,
  body: {'data': data},
);

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(finder, findsOneWidget);
}

/// Holds the screen still and prints a marker, so a host script can capture it.
Future<void> shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(seconds: 1));
  debugPrint('SHOT:$name');
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Moves the active call's start into the past, to stand in for a long call.
Future<void> backdateCall(Duration elapsed) async {
  const state = 'systemState/mainDoctor';
  final doctor = await send('GET', 'http://$host:8080/$documents/$state');
  final entryId =
      ((doctor['fields'] as Map)['activeEntryId'] as Map)['stringValue'];
  await send(
    'PATCH',
    'http://$host:8080/$documents/consultations/$entryId'
        '?updateMask.fieldPaths=startAt',
    body: {
      'fields': {
        'startAt': {
          'timestampValue': DateTime.now()
              .toUtc()
              .subtract(elapsed)
              .toIso8601String(),
        },
      },
    },
  );
}

/// Opens one of the tabs along the bottom.
Future<void> openTab(WidgetTester tester, String label) async {
  final tab = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  await waitFor(tester, tab);
  await tester.tap(tab);
  await tester.pump(const Duration(milliseconds: 500));
}

/// Scrolls to a control before tapping it.
Future<void> tapText(WidgetTester tester, String text) async {
  await waitFor(tester, find.text(text));
  await tester.ensureVisible(find.text(text));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.text(text));
}

/// Taps an action that asks for confirmation, and confirms it.
Future<void> tapAndConfirm(
  WidgetTester tester,
  String text,
  String answer,
) async {
  await tapText(tester, text);
  await tapText(tester, answer);
  // Let the dialog close.
  await tester.pump(const Duration(milliseconds: 500));
}

/// Completes the active call from the queue, which asks first. On the video
/// one tap on Complete Consultation is enough.
Future<void> completeConsultation(WidgetTester tester) async {
  await tapText(tester, 'Complete Consultation');
  await waitFor(tester, find.text('Not Yet'));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.widgetWithText(FilledButton, 'Complete Consultation'));
}

/// Taps an icon-only video control.
Future<void> tapControl(WidgetTester tester, String name) async {
  await waitFor(tester, find.byTooltip(name));
  await tester.tap(find.byTooltip(name));
}

/// Doctor: calls the next patient, which opens the video, then goes back to the
/// queue. The call goes on.
Future<void> callNextFromQueue(WidgetTester tester) async {
  await tapText(tester, 'Call Next');
  await waitFor(tester, find.byTooltip('Hang Up'));
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.byType(BackButton)); // hanging up would complete it
  await waitFor(tester, find.text('In call'));
  await tester.pump(const Duration(seconds: 1));
}

/// Patient: joins from Home, through the service and the doctor.
Future<void> joinFromHome(WidgetTester tester) async {
  await openTab(tester, 'Home');
  await tapText(tester, 'General Practitioner');
  await tapText(tester, 'Dr. A — Demo Doctor');
  await tapText(tester, 'Join Queue');
  // Doctor Details shows an estimate too, so wait until it has closed.
  await waitFor(tester, find.text('You are in the queue'));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> openReviews(WidgetTester tester) async {
  await openTab(tester, 'Home');
  await tapText(tester, 'Priority Review');
  await waitFor(tester, find.text('Pending (1)'));
}

Future<void> signOut(WidgetTester tester) async {
  await openTab(tester, 'Profile');
  await tapText(tester, 'Sign Out');
  await waitFor(tester, find.text('Login'));
}

/// Signs in and opens a tab. Most checks are about the queue. A patient who is
/// being called sees the incoming call instead, so pass null for them.
Future<void> signIn(
  WidgetTester tester,
  String name, {
  String? tab = 'Queue',
}) async {
  await waitFor(tester, find.text('Login'));
  await tester.enterText(find.byType(TextField).first, email(name));
  await tester.enterText(find.byType(TextField).last, password);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(seconds: 1));
  await tapText(tester, 'Login');
  if (tab != null) await openTab(tester, tab);
}

bool _connected = false;

/// Signs out, clears the LOCAL emulator's Firestore and creates an empty queue.
Future<void> resetBackend() async {
  run = DateTime.now().millisecondsSinceEpoch;
  if (!useEmulators) fail('Run with --dart-define=USE_EMULATORS=true');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (!_connected) await connectToEmulators();
  _connected = true;
  await FirebaseAuth.instance.signOut();
  await setUpSend('DELETE', 'http://$host:8080/emulator/$documents');
  await setUpSend(
    'PATCH',
    'http://$host:8080/$documents/systemState/mainDoctor',
    body: {
      'fields': {
        'nextArrivalSequence': {'integerValue': '0'},
        'nextEventSequence': {'integerValue': '0'},
        'nextApprovalSequence': {'integerValue': '0'},
        'waitingEntryIds': {'arrayValue': <String, Object>{}},
        'activeEntryId': {'nullValue': null},
        'prediction': {
          'mapValue': {
            'fields': {
              'baselineMeanMin': {'integerValue': '10'},
              'emaMeanMin': {'integerValue': '10'},
              'alpha': {'doubleValue': 0.1},
              'completedCallCount': {'integerValue': '0'},
              'lastUpdatedEventSequence': {'nullValue': null},
              'modelVersion': {'stringValue': 'fixed-v1-ema-v1'},
            },
          },
        },
      },
    },
  );
}

/// The real app with its real services.
Widget app() => TeleQueueApp(
  accounts: FirebaseAccountService(),
  queue: FirebaseQueueService(),
  priority: FirebasePriorityService(),
  video: LiveKitVideoService(),
  sampleMc: FirebaseSampleMcService(),
);

/// The patient's countdown, up to a minute after it stood at [minutes].
Finder countdownFrom(int minutes) =>
    find.textContaining(RegExp('^≈ ($minutes:00|${minutes - 1}:[0-5][0-9])\$'));
