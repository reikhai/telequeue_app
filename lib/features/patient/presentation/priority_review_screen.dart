import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import 'priority_status_card.dart';

/// Ask for a review, then follow it. No reason or other text is collected.
class PriorityReviewScreen extends StatefulWidget {
  const PriorityReviewScreen({
    super.key,
    required this.entryId,
    required this.queue,
    required this.priority,
  });
  final String entryId;
  final QueueService queue;
  final PriorityService priority;

  @override
  State<PriorityReviewScreen> createState() => _PriorityReviewScreenState();
}

class _PriorityReviewScreenState extends State<PriorityReviewScreen>
    with QueueActions {
  late final _entry = widget.queue.myEntry(widget.entryId);

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Priority Review',
    children: [
      LiveBuilder<QueueEntry?>(
        stream: _entry,
        isEmpty: (entry) => entry == null,
        builder: (context, live) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!live.isLive) const OfflineNotice(),
            ..._content(live.value, live.isLive),
          ],
        ),
      ),
      ...errorNotice,
    ],
  );

  List<Widget> _content(QueueEntry? entry, bool isLive) {
    if (entry?.state != 'WAITING') {
      return const [
        TeleQueueCard(
          child: Text('Priority Review is only available while you wait.'),
        ),
      ];
    }
    final requestId = entry!.priorityRequestId;
    final text = Theme.of(context).textTheme;
    return [
      if (requestId != null)
        PriorityStatusCard(
          key: ValueKey(requestId),
          requestId: requestId,
          priority: widget.priority,
        )
      else ...[
        const SizedBox(height: 16),
        const Icon(
          Icons.assignment_turned_in_outlined,
          size: 72,
          color: AppColors.primary,
        ),
        const SizedBox(height: 16),
        Text(
          'Request Priority Review',
          textAlign: TextAlign.center,
          style: text.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Ask the doctor to see you earlier. Your place changes only if they '
          'approve. You can ask once, and it is not for emergencies.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: busy || !isLive
              ? null
              : () => run(widget.priority.requestPriority),
          child: BusyLabel('Submit Request', busy: busy),
        ),
      ],
    ];
  }
}
