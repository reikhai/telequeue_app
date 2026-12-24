import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import 'doctor_listing_screen.dart';

/// Reminds a called patient, on every tab, that the doctor is waiting.
class CallBanner extends StatelessWidget {
  const CallBanner({super.key, required this.onJoin});

  /// Null while the connection is lost.
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Material(
      color: AppColors.success,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: Row(
            children: [
              const Icon(Icons.videocam, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  liveRegion: true, // read aloud when it appears
                  child: const Text(
                    '$doctorName is waiting',
                    // Large text must not push the page off a small screen.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.onSuccessSoft,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.textSecondary,
                  backgroundBuilder: (context, states, child) => child!,
                ),
                onPressed: onJoin,
                child: const Text('Join'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
