import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../doctor_feed.dart';

const _statuses = {
  'PENDING': 'Pending',
  'APPROVED': 'Approved',
  'REJECTED': 'Rejected',
};

/// Priority requests from patients who are waiting now.
class DoctorReviewsScreen extends StatefulWidget {
  const DoctorReviewsScreen({
    super.key,
    required this.feed,
    required this.priority,
  });
  final DoctorFeed feed;
  final PriorityService priority;

  @override
  State<DoctorReviewsScreen> createState() => _DoctorReviewsState();
}

class _DoctorReviewsState extends State<DoctorReviewsScreen> with QueueActions {
  String _status = 'PENDING';

  Future<void> _decide(QueueEntry entry, {required bool approve}) async {
    final confirmed = await confirm(
      context,
      title: approve ? 'Approve this request?' : 'Reject this request?',
      message: approve
          ? '${entry.label} will move ahead of patients without approval. '
                'This cannot be undone.'
          : '${entry.label} will keep their normal place in the queue. '
                'This cannot be undone.',
      confirmLabel: approve ? 'Yes, Approve' : 'Yes, Reject',
      cancelLabel: 'Not Yet',
      isDanger: !approve,
    );
    if (!confirmed || !mounted) return;
    await run(
      () => widget.priority.reviewPriority(
        entry.priorityRequestId!,
        approve: approve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.feed,
    builder: (context, _) => TeleQueueScaffold(
      title: 'Priority Review',
      children: widget.feed.isReady
          ? _reviews()
          : [QueueLoading(failed: widget.feed.failed)],
    ),
  );

  List<Widget> _reviews() {
    final feed = widget.feed;
    final entries = feed.withReview(_status);
    return [
      if (!feed.isLive) const OfflineNotice(),
      SegmentedPills(
        options: {
          for (final MapEntry(key: status, value: label) in _statuses.entries)
            status: '$label (${feed.withReview(status).length})',
        },
        selected: _status,
        onSelected: (status) => setState(() => _status = status),
      ),
      ...errorNotice,
      if (entries.isEmpty)
        TeleQueueCard(
          child: Text('No ${_statuses[_status]!.toLowerCase()} requests.'),
        ),
      for (final entry in entries) _request(entry, feed.requestOf(entry)!),
    ];
  }

  Widget _request(QueueEntry entry, PriorityRequest request) {
    final text = Theme.of(context).textTheme;
    final canAct = widget.feed.isLive && !busy;
    final time = request.requestedAt;
    return TeleQueueCard(
      key: ValueKey(entry.priorityRequestId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Moves the time to its own line when the text is large.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  entry.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (time != null)
                  Text(
                    'Requested ${TimeOfDay.fromDateTime(time).format(context)}',
                    style: text.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text('Now at position ${entry.position}'),
          if (request.status == 'PENDING') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: dangerOutlinedStyle,
                    onPressed: canAct
                        ? () => _decide(entry, approve: false)
                        : null,
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: canAct
                        ? () => _decide(entry, approve: true)
                        : null,
                    child: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
