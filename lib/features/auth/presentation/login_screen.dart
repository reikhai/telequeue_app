import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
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
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: CustomPaint(
        painter: const _WavePainter(),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: _Logo()),
                    const SizedBox(height: 16),
                    Text(
                      'TeleQueue',
                      textAlign: TextAlign.center,
                      style: text.headlineMedium?.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 32),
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
          ),
        ),
      ),
    );
  }
}

/// A heart with a pulse line across it.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      alignment: Alignment.center,
      children: [
        ShaderMask(
          shaderCallback: brandGradient.createShader,
          child: const Icon(Icons.favorite, size: 104, color: Colors.white),
        ),
        const CustomPaint(size: Size(76, 40), painter: _PulsePainter()),
      ],
    ),
  );
}

class _PulsePainter extends CustomPainter {
  const _PulsePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const points = [
      (0.0, 0.5),
      (0.28, 0.5),
      (0.38, 0.2),
      (0.5, 0.9),
      (0.6, 0.35),
      (0.68, 0.5),
      (1.0, 0.5),
    ];
    final path = Path();
    for (final (i, (x, y)) in points.indexed) {
      i == 0
          ? path.moveTo(x * size.width, y * size.height)
          : path.lineTo(x * size.width, y * size.height);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PulsePainter old) => false;
}

/// Two soft waves along the bottom of the screen.
class _WavePainter extends CustomPainter {
  const _WavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    void wave(Color color, double left, double right) => canvas.drawPath(
      Path()
        ..moveTo(0, size.height - left)
        ..cubicTo(
          size.width * 0.35,
          size.height - left + 60,
          size.width * 0.6,
          size.height - right + 40,
          size.width,
          size.height - right,
        )
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color,
    );
    wave(AppColors.primarySoft, 90, 130);
    wave(AppColors.wave, 60, 90);
  }

  @override
  bool shouldRepaint(_WavePainter old) => false;
}
