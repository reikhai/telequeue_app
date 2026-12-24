import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_logo.dart';
import '../../../services/account_service.dart';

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
  bool _showPassword = false;
  String? _emailError;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_submitting) return;
    final email = _email.text.trim();
    setState(() {
      _error = null;
      _emailError = email.isEmpty ? 'Enter your email.' : null;
      _passwordError = _password.text.isEmpty ? 'Enter your password.' : null;
      _submitting = _emailError == null && _passwordError == null;
    });
    if (!_submitting) return;
    String? error;
    try {
      await widget.accounts.signIn(email, _password.text);
    } on SignInException catch (e) {
      error = switch (e.failure) {
        SignInFailure.credentials => 'Sign-in failed. Check your credentials.',
        SignInFailure.connection => 'Could not connect. Please try again.',
        SignInFailure.disabled =>
          'This account is disabled. Contact the project administrator.',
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const _Header(),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(Icons.mail_outline),
                          errorText: _emailError,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _password,
                        obscureText: !_showPassword,
                        onSubmitted: (_) => _signIn(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          errorText: _passwordError,
                          suffixIcon: IconButton(
                            tooltip: _showPassword
                                ? 'Hide password'
                                : 'Show password',
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_error != null)
                        FeedbackBanner(_error!, kind: FeedbackKind.error),
                      FilledButton(
                        onPressed: _submitting ? null : _signIn,
                        child: BusyLabel(
                          'Login',
                          busy: _submitting,
                          busyLabel: 'Signing in...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const SimulationNotice(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name and picture on a purple background, up to the top of the screen.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      gradient: brandGradient,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                const TeleQueueLogo(size: 44),
                Text(
                  'TeleQueue',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const DoctorIllustration(width: 208),
          ],
        ),
      ),
    ),
  );
}
