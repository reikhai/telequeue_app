import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import '../core/widgets/spinner.dart';
import '../core/widgets/telequeue_logo.dart';

/// Continues the phone's own launch screen while the app finds out who is
/// signed in. It adds no waiting time. The logo and name must stay where
/// `LaunchScreen.storyboard` puts them, so that nothing jumps.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            const TeleQueueLogo(size: 112),
            Transform.translate(
              offset: const Offset(0, 84),
              child: const Text(
                'TeleQueue',
                // Part of the picture, like the launch screen's.
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 32,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  color: Colors.white,
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, 148),
              child: const Spinner(color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}
