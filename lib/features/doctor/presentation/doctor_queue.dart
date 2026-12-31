import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/pulse_dot.dart';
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
    required this.onSampleMc,
  });
  final DoctorFeed feed;
  final QueueService queue;
  final VideoService video;

  /// Opens the sample certificate of a completed consultation.
  final ValueChanged<QueueEntry> onSampleMc;

  @override
  State<DoctorQueue> createState() => _DoctorQueueState();
}

class _DoctorQueueState extends State<DoctorQueue> with QueueActions {
  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  void _openVideo(String entryId) => _open(
    VideoCallScreen(
      entryId: entryId,
      queue: widget.queue,
      video: widget.video,
      isDoctor: true,
      onSampleMc: widget.onSampleMc,
    ),
  );

  /// Calls the next patient and goes straight to the video with them.
  Future<void> _callNext() async {
    String? entryId;
    await run(() async => entryId = await widget.queue.callNext());
    if (entryId != null && mounted) _openVideo(entryId!);
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    if (!feed.isReady) {
      return PageBody(
        children: [QueueLoading(failed: feed.failed, onRetry: feed.retry)],
      );
    }
    final canAct = feed.isLive && !busy;
    final activeEntryId = feed.activeEntryId;
    return PageBody(
      footer: activeEntryId != null
          ? null
          : FilledButton(
              onPressed: canAct && feed.isOnline && feed.waiting.isNotEmpty
                  ? _callNext
                  : null,
              child: BusyLabel('Call Next', busy: busy),
            ),
      children: [
        if (!feed.isLive) const OfflineNotice(),
        if (!feed.isOnline)
          const FeedbackBanner(
            'You are offline. Go online from Home to call patients.',
            kind: FeedbackKind.away,
          ),
        ...errorNotice,
        if (activeEntryId != null) _active(activeEntryId, canAct),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  'Current Queue (${feed.waiting.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 6),
              PulseDot(isLive: feed.isLive),
            ],
          ),
        ),
        if (feed.waiting.isEmpty)
          const PageIntro(
            picture: IconBadge(Icons.groups_outlined, size: 96),
            title: 'No patients waiting.',
          ),
        for (final entry in feed.waiting)
          _QueueEntryTile(
            key: ValueKey(entry.id),
            entry: entry,
            isPaused: !feed.isOnline,
            reviewStatus: feed.requestOf(entry)?.status,
          ),
      ],
    );
  }

  Widget _active(String entryId, bool canAct) => TeleQueueCard(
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
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: canAct ? () => _openVideo(entryId) : null,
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
                    onSampleMc: widget.onSampleMc,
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
    required this.isPaused,
    required this.reviewStatus,
  });
  final QueueEntry entry;

  /// While the doctor is offline, there is no estimate.
  final bool isPaused;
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
    // Large text needs the end of the row too.
    final isLarge = hasLargeText(context);
    final wait = Text(
      isPaused ? 'Paused' : '≈ ${wholeMinutes(entry.etaEmaMinutes)}',
      semanticsLabel: isPaused
          ? 'Wait paused'
          : 'Waits about ${wholeMinutes(entry.etaEmaMinutes)}',
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        color: AppColors.primaryDark,
      ),
    );
    return TeleQueueCard(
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
                  joined == null
                      ? 'Joined just now'
                      : 'Joined ${TimeOfDay.fromDateTime(joined).format(context)}',
                  style: text.bodySmall,
                ),
                if (isLarge) wait,
                if (status != null) ...[
                  const SizedBox(height: 8),
                  entry.isApproved
                      ? const StatusChip.priority()
                      : StatusChip.review(status),
                ],
              ],
            ),
          ),
          if (!isLarge) ...[const SizedBox(width: 12), wait],
        ],
      ),
    );
  }
}
