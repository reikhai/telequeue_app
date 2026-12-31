import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'page_intro.dart';
import 'queue_actions.dart';
import 'reconnect.dart';
import 'spinner.dart';
import 'telequeue_card.dart';

enum FeedbackKind { info, warning, error, away }

class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner(
    this.text, {
    super.key,
    this.kind = FeedbackKind.info,
    this.action,
  });
  final String text;
  final FeedbackKind kind;

  /// A small button at the end.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (icon, color, background) = switch (kind) {
      FeedbackKind.info => (
        Icons.info_outline,
        AppColors.onInfoSoft,
        AppColors.infoSoft,
      ),
      FeedbackKind.warning => (
        Icons.wifi_off,
        AppColors.onWarningSoft,
        AppColors.warningSoft,
      ),
      FeedbackKind.away => (
        Icons.bedtime_outlined,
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
        crossAxisAlignment: action == null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.4, color: color),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Says that what is shown may be old. It goes away by itself once connected.
class OfflineNotice extends StatefulWidget {
  const OfflineNotice({
    super.key,
    this.effect = ' Positions and waiting times may be out of date.',
  });

  /// What the lost connection means for this page.
  final String effect;

  @override
  State<OfflineNotice> createState() => _OfflineNoticeState();
}

class _OfflineNoticeState extends State<OfflineNotice> with Retrying {
  @override
  Widget build(BuildContext context) => FeedbackBanner(
    '${hasRetried ? 'Still no connection.' : 'Connection lost.'}'
    '${widget.effect}',
    kind: FeedbackKind.warning,
    action: TextButton(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.onWarningSoft,
        disabledForegroundColor: AppColors.onWarningSoft,
      ),
      onPressed: isTrying ? null : retry,
      child: Text(isTrying ? 'Trying...' : 'Retry'),
    ),
  );
}

/// Shown until the queue, or something else, has loaded. When that fails or
/// takes too long, it offers to try again.
class QueueLoading extends StatefulWidget {
  const QueueLoading({
    super.key,
    this.what = 'queue',
    this.failed = false,
    this.note = '',
    this.onRetry,
  });
  final String what;
  final bool failed;

  /// Added to the failure message.
  final String note;

  /// Reads again after [failed], which ended the reading.
  final VoidCallback? onRetry;

  @override
  State<QueueLoading> createState() => _QueueLoadingState();
}

class _QueueLoadingState extends State<QueueLoading> with Retrying {
  /// Without a connection there is no error, only silence.
  late final Timer _limit;
  bool _isLate = false;

  @override
  void initState() {
    super.initState();
    _limit = Timer(
      const Duration(seconds: 10),
      () => setState(() => _isLate = true),
    );
  }

  @override
  void dispose() {
    _limit.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.failed || _isLate || isTrying || hasRetried
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageIntro(
              picture: const IconBadge(Icons.cloud_off_outlined, size: 96),
              title: hasRetried
                  ? 'Still could not load the ${widget.what}'
                  : 'Could not load the ${widget.what}',
              detail: 'Check your connection.${widget.note}',
            ),
            FilledButton(
              onPressed: isTrying ? null : () => retry(widget.onRetry),
              child: BusyLabel(
                'Try Again',
                busy: isTrying,
                busyLabel: 'Trying...',
              ),
            ),
            const SizedBox(height: 16),
          ],
        )
      : Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Spinner(),
              const SizedBox(height: 16),
              Text('Loading the ${widget.what}...'),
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
