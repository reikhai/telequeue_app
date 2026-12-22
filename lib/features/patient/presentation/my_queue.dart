import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../patient_feed.dart';
import 'doctor_listing_screen.dart';
import 'priority_status_card.dart';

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
    const SizedBox(height: 24),
    const Icon(Icons.groups_outlined, size: 72, color: AppColors.primary),
    const SizedBox(height: 16),
    Text(
      'No active queue',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge,
    ),
    const SizedBox(height: 8),
    const Text('Choose a doctor to join a queue.', textAlign: TextAlign.center),
    const SizedBox(height: 24),
    FilledButton(
      onPressed: widget.onDoctors,
      child: const Text('Choose a Doctor'),
    ),
  ];

  List<Widget> _called(bool isLive) => [
    TeleQueueCard(
      color: AppColors.primarySoft,
      child: Center(
        child: Text(
          'Doctor called you',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    ),
    FilledButton.icon(
      onPressed: isLive ? widget.onVideo : null,
      icon: const Icon(Icons.videocam_outlined),
      label: const Text('Join Simulated Video'),
    ),
  ];

  List<Widget> _waiting(QueueEntry entry, bool isLive) {
    final text = Theme.of(context).textTheme;
    return [
      TeleQueueCard(
        color: AppColors.primarySoft,
        child: Column(
          children: [
            Text('You are in the queue', style: text.titleMedium),
            Text('With $doctorName', style: text.bodySmall),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(cornerRadius),
              ),
              child: Column(
                children: [
                  const Text('Queue Position'),
                  Text(
                    '${entry.position}',
                    style: text.displayMedium?.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const Divider(height: 24, color: AppColors.border),
                  Text(
                    isLive ? 'Estimated Waiting Time' : 'Last Known Estimate',
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Balances the button, so the time stays centred.
                      const SizedBox(width: 48),
                      Flexible(
                        child: Text(
                          entry.etaEmaMinutes == null
                              ? 'Unavailable'
                              : '≈ ${wholeMinutes(entry.etaEmaMinutes)}',
                          textAlign: TextAlign.center,
                          style: text.headlineSmall,
                        ),
                      ),
                      const _EstimateInfo(),
                    ],
                  ),
                  Text(
                    [
                      'May change',
                      if (entry.etaCalculatedAt case final time?)
                        'Last updated '
                            '${TimeOfDay.fromDateTime(time).format(context)}',
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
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
  const _EstimateInfo();

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'How this works',
    icon: const Icon(Icons.info_outline, color: AppColors.primary),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('How this works'),
        content: const Text(
          'Approved priority patients are seen first, then everyone else in '
          'the order they joined.\n\n'
          'The estimate (Adaptive EMA) follows how long recent simulated calls '
          'took. It updates when the queue changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}
