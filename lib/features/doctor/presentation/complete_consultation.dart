import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/every_second.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import 'completed_calls.dart';

/// Confirms the end of the active call, then shows what the server recorded.
/// There are no notes: none are ever collected.
class CompleteConsultationScreen extends StatefulWidget {
  const CompleteConsultationScreen({
    super.key,
    required this.entryId,
    required this.queue,
    required this.onSampleMc,
  });
  final String entryId;
  final QueueService queue;
  final ValueChanged<QueueEntry> onSampleMc;

  @override
  State<CompleteConsultationScreen> createState() =>
      _CompleteConsultationScreenState();
}

class _CompleteConsultationScreenState extends State<CompleteConsultationScreen>
    with QueueActions {
  late final _entry = widget.queue.myEntry(widget.entryId);

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Complete Consultation',
    children: [
      LiveBuilder<QueueEntry?>(
        stream: _entry,
        isEmpty: (entry) => entry == null,
        builder: (context, live) {
          final entry = live.value;
          if (entry == null) return const QueueLoading(failed: true);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!live.isLive) const OfflineNotice(),
              if (entry.state == 'COMPLETED')
                CompletionSummary(entry: entry, onSampleMc: widget.onSampleMc)
              else
                ..._confirm(entry, live.isLive),
            ],
          );
        },
      ),
      ...errorNotice,
    ],
  );

  List<Widget> _confirm(QueueEntry entry, bool isLive) => [
    PageIntro(
      picture: const IconBadge(Icons.videocam_outlined, size: 120),
      title: 'End the consultation with ${entry.label}?',
      detail: 'This ends it for both people and cannot be undone.',
    ),
    if (entry.callConnectedAt case final startedAt?)
      DetailRow(
        icon: Icons.schedule,
        label: 'Duration so far',
        value: ElapsedTime(startedAt, format: minutesAndSeconds),
      ),
    FilledButton(
      onPressed: busy || !isLive || entry.state != 'IN_CALL'
          ? null
          : () => run(widget.queue.completeCall),
      child: BusyLabel('Complete Consultation', busy: busy),
    ),
    const SizedBox(height: 8),
    TextButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Not Yet'),
    ),
  ];
}

/// Says that the consultation is over, to the doctor and the patient.
class CompletedIntro extends StatelessWidget {
  const CompletedIntro({super.key});

  @override
  Widget build(BuildContext context) => const PageIntro(
    picture: IconBadge(
      Icons.check,
      size: 120,
      color: AppColors.success,
      background: AppColors.successSoft,
    ),
    title: 'Simulated consultation completed',
  );
}

/// The server's times for a completed call.
class CompletionSummary extends StatelessWidget {
  const CompletionSummary({
    super.key,
    required this.entry,
    required this.onSampleMc,
  });
  final QueueEntry entry;
  final ValueChanged<QueueEntry> onSampleMc;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CompletedIntro(),
        Column(
          children: [
            DetailRow(
              icon: Icons.person_outline,
              label: 'Patient',
              value: Text(entry.label),
            ),
            DetailRow(
              icon: Icons.schedule,
              label: 'Duration',
              value: Text(callLength(entry.talkMinutes)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.popUntil(context, (page) => page.isFirst),
          child: const Text('Return to Queue'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => onSampleMc(entry),
          child: const Text('Issue Sample MC'),
        ),
      ],
    );
  }
}

/// Time since both people were connected, updated every second. For
/// information only: the server records the real times.
class ElapsedTime extends StatelessWidget {
  const ElapsedTime(this.startedAt, {super.key, required this.format});
  final DateTime startedAt;
  final String Function(Duration) format;

  @override
  Widget build(BuildContext context) => EverySecond(
    builder: (context) {
      final elapsed = DateTime.now().difference(startedAt);
      // The phone's clock can be slightly behind the server's.
      return Text(format(elapsed.isNegative ? Duration.zero : elapsed));
    },
  );
}
