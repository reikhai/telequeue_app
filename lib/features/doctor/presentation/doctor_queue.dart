import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../../../services/video_service.dart';
import '../../consultation/presentation/video_call_screen.dart';
import '../doctor_feed.dart';
import 'complete_consultation.dart';

/// The active consultation and the waiting list. The server picks the next
/// patient, not this screen.
class DoctorQueue extends StatefulWidget {
  const DoctorQueue({
    super.key,
    required this.feed,
    required this.queue,
    required this.video,
  });
  final DoctorFeed feed;
  final QueueService queue;
  final VideoService video;

  @override
  State<DoctorQueue> createState() => _DoctorQueueState();
}

class _DoctorQueueState extends State<DoctorQueue> with QueueActions {
  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    if (!feed.isReady) {
      return PageBody(children: [QueueLoading(failed: feed.failed)]);
    }
    final canAct = feed.isLive && !busy;
    final activeEntryId = feed.activeEntryId;
    return PageBody(
      footer: activeEntryId != null
          ? null
          : FilledButton(
              onPressed: canAct && feed.waiting.isNotEmpty
                  ? () => run(widget.queue.callNext)
                  : null,
              child: BusyLabel('Call Next', busy: busy),
            ),
      children: [
        if (!feed.isLive) const OfflineNotice(),
        ...errorNotice,
        if (activeEntryId != null) _active(activeEntryId, canAct),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Current Queue (${feed.waiting.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (feed.waiting.isEmpty)
          const TeleQueueCard(child: Text('No patients waiting.')),
        for (final entry in feed.waiting)
          _QueueEntryTile(
            key: ValueKey(entry.id),
            entry: entry,
            reviewStatus: feed.requestOf(entry)?.status,
          ),
        if (feed.model case final model?)
          // Both methods, for the project's comparison. Closed until needed.
          DetailsTile(
            key: const ValueKey('prediction'), // stays open as calls change
            title: 'Prediction details',
            child: Text(
              [
                'EMA average: ${model.emaMeanMin.toStringAsFixed(1)} min',
                'Fixed average: ${model.baselineMeanMin.toStringAsFixed(1)} min',
                'Alpha: ${model.alpha}',
                'Completed calls: ${model.completedCallCount}',
                for (final entry in feed.waiting)
                  '${entry.label}: EMA ${wholeMinutes(entry.etaEmaMinutes)}, '
                      'fixed ${wholeMinutes(entry.etaFixedMinutes)}',
              ].join('\n'),
            ),
          ),
      ],
    );
  }

  Widget _active(String entryId, bool canAct) => TeleQueueCard(
    color: AppColors.primarySoft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _ActivePatient(
              key: ValueKey(entryId),
              entryId: entryId,
              queue: widget.queue,
            ),
            const StatusChip.inCall(),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: canAct
              ? () => _open(
                  VideoCallScreen(
                    entryId: entryId,
                    queue: widget.queue,
                    video: widget.video,
                    isDoctor: true,
                  ),
                )
              : null,
          icon: const Icon(Icons.videocam_outlined),
          label: const Text('Join Simulated Video'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: canAct
              ? () => _open(
                  CompleteConsultationScreen(
                    entryId: entryId,
                    queue: widget.queue,
                  ),
                )
              : null,
          child: const Text('Complete Consultation'),
        ),
      ],
    ),
  );
}

class _ActivePatient extends StatefulWidget {
  const _ActivePatient({super.key, required this.entryId, required this.queue});
  final String entryId;
  final QueueService queue;

  @override
  State<_ActivePatient> createState() => _ActivePatientState();
}

class _ActivePatientState extends State<_ActivePatient> {
  late final _entry = widget.queue.myEntry(widget.entryId);

  @override
  Widget build(BuildContext context) => StreamBuilder<Live<QueueEntry?>>(
    stream: _entry,
    builder: (context, snapshot) => Text(switch (snapshot.data?.value) {
      final entry? => 'With ${entry.label}',
      null => '',
    }, style: Theme.of(context).textTheme.titleLarge),
  );
}

class _QueueEntryTile extends StatelessWidget {
  const _QueueEntryTile({
    super.key,
    required this.entry,
    required this.reviewStatus,
  });
  final QueueEntry entry;
  final String? reviewStatus;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final joined = entry.joinedAt;
    // The tier comes from the entry, which is what the order is based on.
    final status = entry.isApproved
        ? 'APPROVED'
        : reviewStatus == 'APPROVED'
        ? null
        : reviewStatus;
    return TeleQueueCard(
      // Backs up the Approved chip; never the only sign.
      color: entry.isApproved ? AppColors.prioritySoft : AppColors.surface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 44),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(cornerRadius),
            ),
            child: Text(
              '${entry.position}',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(color: AppColors.primaryDark),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${joined == null ? 'Joined just now' : 'Joined ${TimeOfDay.fromDateTime(joined).format(context)}'}'
                  ' · ≈ ${wholeMinutes(entry.etaEmaMinutes)} wait',
                  style: text.bodySmall,
                ),
                if (status != null) ...[
                  const SizedBox(height: 8),
                  entry.isApproved
                      ? const StatusChip.priority()
                      : StatusChip.review(status),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
