import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'account_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(TeleQueueApp(accounts: FirebaseAccountService()));
}

class TeleQueueApp extends StatelessWidget {
  const TeleQueueApp({super.key, required this.accounts});
  final AccountService accounts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TeleQueue (Simulation)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.blue),
      home: AuthGate(accounts: accounts),
    );
  }
}

/// Shows the login screen when signed out, otherwise the user's role home.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.accounts});
  final AccountService accounts;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Created once, so that rebuilds do not resubscribe.
  late final Stream<String?> _uidChanges = widget.accounts.uidChanges;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: _uidChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        final uid = snapshot.data;
        if (uid == null) return LoginScreen(accounts: widget.accounts);
        return RoleGate(
          key: ValueKey(uid),
          uid: uid,
          accounts: widget.accounts,
        );
      },
    );
  }
}

/// Routes by role. This is for display only: later steps must check roles in
/// trusted backend code.
class RoleGate extends StatefulWidget {
  const RoleGate({super.key, required this.uid, required this.accounts});
  final String uid;
  final AccountService accounts;

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  // Read once per sign-in, not on every rebuild.
  late final Future<String?> _role = widget.accounts.fetchRole(widget.uid);

  @override
  Widget build(BuildContext context) {
    final signOut = widget.accounts.signOut;
    return FutureBuilder<String?>(
      future: _role,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LoadingScreen();
        }
        if (snapshot.data == null) {
          return StatusScreen(
            message:
                'Account role unavailable. Contact the project administrator.',
            onSignOut: signOut,
          );
        }
        return switch (snapshot.data) {
          'PATIENT' => RoleHome(title: 'Patient Home', onSignOut: signOut),
          'DOCTOR' => RoleHome(title: 'Doctor Home', onSignOut: signOut),
          _ => StatusScreen(
            message: 'Unrecognised account role.',
            onSignOut: signOut,
          ),
        };
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.accounts});
  final AccountService accounts;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    String? error;
    try {
      await widget.accounts.signIn(_email.text.trim(), _password.text);
    } on SignInException catch (e) {
      error = switch (e.failure) {
        SignInFailure.credentials => 'Sign-in failed. Check your credentials.',
        SignInFailure.connection => 'Could not connect. Please try again.',
      };
    } catch (_) {
      error = 'Could not sign in. Please try again.';
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TeleQueue — Test Login')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Non-clinical simulation only'),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Test account email',
                  ),
                ),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _submitting ? null : _signIn,
                  child: Text(_submitting ? 'Signing in...' : 'Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RoleHome extends StatelessWidget {
  const RoleHome({super.key, required this.title, required this.onSignOut});
  final String title;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      actions: [
        TextButton(onPressed: onSignOut, child: const Text('Sign out')),
      ],
    ),
    body: const Center(
      child: Text('Step 01 complete. Queue features come next.'),
    ),
  );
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account setup needed')),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(message)),
          FilledButton(onPressed: onSignOut, child: const Text('Sign out')),
        ],
      ),
    ),
  );
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
