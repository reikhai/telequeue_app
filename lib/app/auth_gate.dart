import 'package:flutter/material.dart';

import '../core/widgets/feedback_banner.dart';
import '../core/widgets/spinner.dart';
import '../core/widgets/telequeue_scaffold.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/doctor/presentation/doctor_shell.dart';
import '../features/patient/presentation/patient_shell.dart';
import '../services/account_service.dart';
import '../services/priority_service.dart';
import '../services/queue_service.dart';
import '../services/sample_mc_service.dart';
import '../services/video_service.dart';
import 'splash_screen.dart';

/// Shows the login screen when signed out, otherwise the user's role home.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.accounts,
    required this.queue,
    required this.priority,
    required this.video,
    required this.sampleMc,
  });
  final AccountService accounts;
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final SampleMcService sampleMc;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Created once, so that rebuilds do not resubscribe.
  late final Stream<String?> _uidChanges = widget.accounts.uidChanges;

  /// Whether the app is still opening, so that the splash screen stays up.
  bool _isLaunching = true;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: _uidChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }
        final uid = snapshot.data;
        if (uid == null) {
          _isLaunching = false;
          return LoginScreen(accounts: widget.accounts);
        }
        return RoleGate(
          key: ValueKey(uid),
          uid: uid,
          isLaunching: _isLaunching,
          accounts: widget.accounts,
          queue: widget.queue,
          priority: widget.priority,
          video: widget.video,
          sampleMc: widget.sampleMc,
        );
      },
    );
  }
}

/// Routes by role. This is for display only: the server checks the role for
/// every read and action.
class RoleGate extends StatefulWidget {
  const RoleGate({
    super.key,
    required this.uid,
    required this.isLaunching,
    required this.accounts,
    required this.queue,
    required this.priority,
    required this.video,
    required this.sampleMc,
  });
  final String uid;

  /// Whether this follows the splash screen and not the login screen.
  final bool isLaunching;
  final AccountService accounts;
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final SampleMcService sampleMc;

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  // Read once per sign-in or retry, not on every rebuild.
  late Future<String?> _role = widget.accounts.fetchRole(widget.uid);

  @override
  Widget build(BuildContext context) {
    final signOut = widget.accounts.signOut;
    return FutureBuilder<String?>(
      future: _role,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.isLaunching
              ? const SplashScreen()
              : const LoadingScreen();
        }
        if (snapshot.hasError) {
          return TeleQueueScaffold(
            title: 'TeleQueue',
            children: [
              QueueLoading(
                key: ObjectKey(_role),
                what: 'account',
                failed: true,
                onRetry: () => setState(() {
                  _role = widget.accounts.fetchRole(widget.uid);
                }),
              ),
              TextButton(onPressed: signOut, child: const Text('Sign Out')),
            ],
          );
        }
        if (snapshot.data == null) {
          return StatusScreen(
            message:
                'Account role unavailable. Contact the project administrator.',
            onSignOut: signOut,
          );
        }
        return switch (snapshot.data) {
          'PATIENT' => PatientShell(
            uid: widget.uid,
            queue: widget.queue,
            priority: widget.priority,
            video: widget.video,
            sampleMc: widget.sampleMc,
            onSignOut: signOut,
          ),
          'DOCTOR' => DoctorShell(
            queue: widget.queue,
            priority: widget.priority,
            video: widget.video,
            sampleMc: widget.sampleMc,
            onSignOut: signOut,
          ),
          _ => StatusScreen(
            message: 'Unrecognised account role.',
            onSignOut: signOut,
          ),
        };
      },
    );
  }
}

class StatusScreen extends StatelessWidget {
  const StatusScreen({
    super.key,
    required this.message,
    required this.onSignOut,
  });
  final String message;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Account setup needed',
    children: [
      FeedbackBanner(message, kind: FeedbackKind.error),
      FilledButton(onPressed: onSignOut, child: const Text('Sign Out')),
    ],
  );
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Spinner()));
}
