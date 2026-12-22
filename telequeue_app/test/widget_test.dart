import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telequeue_app/account_service.dart';
import 'package:telequeue_app/main.dart';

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

void main() {
  late FakeAccounts accounts;
  setUp(() => accounts = FakeAccounts());

  Future<void> signIn(
    WidgetTester tester,
    String user, {
    String password = 'correct',
  }) async {
    await tester.pumpWidget(TeleQueueApp(accounts: accounts));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '$user@example.test');
    await tester.enterText(find.byType(TextField).last, password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
  }

  testWidgets('S01-T01, T07: Patient sees only Patient Home', (tester) async {
    await signIn(tester, 'patient');
    expect(find.text('Patient Home'), findsOneWidget);
    expect(find.textContaining('Doctor'), findsNothing);
  });

  testWidgets('S01-T02: Doctor sees Doctor Home', (tester) async {
    await signIn(tester, 'doctor');
    expect(find.text('Doctor Home'), findsOneWidget);
  });

  testWidgets('S01-T03: wrong password shows a generic error', (tester) async {
    await signIn(tester, 'patient', password: 'wrong');
    expect(
      find.text('Sign-in failed. Check your credentials.'),
      findsOneWidget,
    );
    expect(find.text('Patient Home'), findsNothing);
  });

  testWidgets('S01-T04: sign out, then in as another role', (tester) async {
    await signIn(tester, 'patient');
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await signIn(tester, 'doctor');
    expect(find.text('Doctor Home'), findsOneWidget);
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
}
