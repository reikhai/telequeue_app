import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bottom_sheets.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../patient_feed.dart';
import '../queue_change_text.dart';
import 'priority_status_card.dart';
import 'queue_line.dart';
import 'wait_countdown.dart';

/// The patient's place in the chosen doctor's queue. The position and estimate are
/// the server's; nothing is worked out here.
class MyQueue extends StatefulWidget {
  const MyQueue({
    super.key,
    required this.feed,
    required this.queue,
    required this.priority,
    required this.onDoctors,
    required this.onPriorityReview,
    required this.onVideo,
  });
  final PatientFeed feed;
  final QueueService queue;
  final PriorityService priority;
  final VoidCallback onDoctors;
  final VoidCallback onPriorityReview;
  final VoidCallback onVideo;

  @override
  State<MyQueue> createState() => _MyQueueState();
}

class _MyQueueState extends State<MyQueue> with QueueActions {
  Future<void> _cancel() async {
    final confirmed = await confirm(
      context,
      title: 'Leave the queue?',
      message:
          'You will lose your place. If you join again, you will be at the '
          'end.',
      confirmLabel: 'Leave',
      cancelLabel: 'Stay',
      isDanger: true,
    );
    if (confirmed && mounted) await run(widget.queue.cancelQueue);
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    final entry = feed.entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!feed.isLive) const OfflineNotice(),
        if (feed.entryId == null)
          ..._noQueue()
        else
          ...switch (entry?.state) {
            'WAITING' => _waiting(entry!, feed.isLive),
            'IN_CALL' => _called(feed.isLive),
            // Shown for a moment, until the server frees the patient.
            _ => const [
              TeleQueueCard(child: Text('Simulated consultation completed')),
            ],
          },
        ...errorNotice,
      ],
    );
  }

  List<Widget> _noQueue() => [
    const PageIntro(
      picture: DoctorAvatar(radius: 60),
      title: 'No active queue',
      detail: 'Choose a doctor to join a queue.',
    ),
    FilledButton(
      onPressed: widget.onDoctors,
      child: const Text('Choose a Doctor'),
    ),
  ];

  List<Widget> _called(bool isLive) => [
    TeleQueueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Center(child: DoctorAvatar(radius: 40)),
          const SizedBox(height: 16),
          Text(
            'Doctor called you',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: isLive ? widget.onVideo : null,
            icon: const Icon(Icons.videocam_outlined),
            label: const Text('Join Simulated Video'),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _waiting(QueueEntry entry, bool isLive) {
    final text = Theme.of(context).textTheme;
    final isPaused = !widget.feed.isDoctorOnline;
    final waitStyle = text.headlineMedium?.copyWith(
      color: AppColors.primaryDark,
    );
    return [
      if (isPaused)
        const FeedbackBanner('Doctor offline', kind: FeedbackKind.away),
      TeleQueueCard(
        child: Column(
          children: [
            QueueLine(position: entry.position!, isDoctorOnline: !isPaused),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Balances the button, so the words stay centred.
                const SizedBox(width: 48),
                Flexible(
                  child: Text(
                    isLive ? 'Estimated wait' : 'Last known wait',
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ),
                _EstimateInfo(updatedAt: entry.etaCalculatedAt),
              ],
            ),
            isPaused
                ? Text('Paused', style: waitStyle)
                : WaitCountdown(
                    entry: entry,
                    isLive: isLive,
                    hasRing: true,
                    textAlign: TextAlign.center,
                    style: waitStyle,
                  ),
            if (entry.lastChange case final change? when !isPaused) ...[
              const SizedBox(height: 8),
              Text(
                change.summary,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(
                  color: change.isBetter
                      ? AppColors.onSuccessSoft
                      : AppColors.onWarningSoft,
                ),
              ),
            ],
          ],
        ),
      ),
      if (entry.priorityRequestId case final requestId?)
        PriorityStatusCard(
          key: ValueKey(requestId),
          requestId: requestId,
          priority: widget.priority,
          onTap: widget.onPriorityReview,
        )
      else ...[
        OutlinedButton(
          onPressed: isLive ? widget.onPriorityReview : null,
          child: const Text('Request Priority Review'),
        ),
        const SizedBox(height: 8),
      ],
      OutlinedButton(
        style: dangerOutlinedStyle,
        onPressed: busy || !isLive ? null : _cancel,
        child: BusyLabel('Cancel Queue', busy: busy),
      ),
    ];
  }
}

/// Explains the order and the estimate when tapped.
class _EstimateInfo extends StatelessWidget {
  const _EstimateInfo({required this.updatedAt});
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'How this works',
    icon: const Icon(Icons.info_outline, color: AppColors.primary),
    onPressed: () => showInfo(
      context,
      title: 'How this works',
      message: [
        'Approved priority patients go first, then by joining time.',
        'The estimate follows recent call lengths (Adaptive EMA) and may '
            'change.',
        if (updatedAt case final time?)
          'Last updated ${TimeOfDay.fromDateTime(time).format(context)}',
      ].join('\n\n'),
    ),
  );
}
