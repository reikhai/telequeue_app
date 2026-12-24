import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pulse_dot.dart';
import '../../../core/widgets/queue_actions.dart';
import '../patient_feed.dart';
import '../../../core/widgets/telequeue_card.dart';

/// How many are waiting and the estimate for someone who joins now.
class WaitingStats extends StatelessWidget {
  const WaitingStats({super.key, required this.feed});
  final PatientFeed feed;

  @override
  Widget build(BuildContext context) {
    final isLive = feed.hasLiveSummary;
    final minutes = feed.summary?.estimatedWaitMinutes;
    final waiting = _Stat(
      mark: PulseDot(isLive: isLive),
      label: 'Patients waiting',
      value: '${feed.summary?.waitingCount ?? '—'}',
    );
    final wait = _Stat(
      label: 'Estimated wait',
      // An unconfirmed estimate is never shown as current.
      value: !isLive || minutes == null
          ? 'Unavailable'
          : '≈ ${wholeMinutes(minutes)}',
    );
    // One above the other when the text is enlarged.
    return hasLargeText(context)
        ? Column(children: [waiting, const SizedBox(height: 12), wait])
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: waiting),
                const VerticalDivider(width: 24, color: AppColors.border),
                Expanded(child: wait),
              ],
            ),
          );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({this.mark, required this.label, required this.value});
  final Widget? mark;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.primaryDark),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (mark != null) ...[mark!, const SizedBox(width: 4)],
            Flexible(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
      ],
    ),
  );
}
