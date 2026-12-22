import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum FeedbackKind { info, success, warning, error }

class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner(this.text, {super.key, this.kind = FeedbackKind.info});
  final String text;
  final FeedbackKind kind;

  @override
  Widget build(BuildContext context) {
    final (icon, color, background) = switch (kind) {
      FeedbackKind.info => (
        Icons.info_outline,
        AppColors.onInfoSoft,
        AppColors.infoSoft,
      ),
      FeedbackKind.success => (
        Icons.check_circle_outline,
        AppColors.onSuccessSoft,
        AppColors.successSoft,
      ),
      FeedbackKind.warning => (
        Icons.wifi_off,
        AppColors.onWarningSoft,
        AppColors.warningSoft,
      ),
      FeedbackKind.error => (
        Icons.error_outline,
        AppColors.onDangerSoft,
        AppColors.dangerSoft,
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(cornerRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.4, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class OfflineNotice extends StatelessWidget {
  const OfflineNotice({super.key});

  @override
  Widget build(BuildContext context) => const FeedbackBanner(
    'Connection interrupted. Positions and waiting times may be out of date. '
    'Reconnecting...',
    kind: FeedbackKind.warning,
  );
}

/// Shown until the queue has loaded, or when it could not be read.
class QueueLoading extends StatelessWidget {
  const QueueLoading({super.key, this.failed = false});
  final bool failed;

  @override
  Widget build(BuildContext context) => failed
      ? const FeedbackBanner(
          'Could not load the queue. Sign out and try again.',
          kind: FeedbackKind.error,
        )
      : const Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Connecting to the queue...'),
            ],
          ),
        );
}

class SimulationNotice extends StatelessWidget {
  const SimulationNotice({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      'Prototype for academic evaluation. No real medical care.',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
    ),
  );
}
