import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/feedback_banner.dart';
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
  });
  final String entryId;
  final QueueService queue;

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
                CompletionSummary(entry: entry)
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
    Column(
      children: [
        DetailRow(
          icon: Icons.person_outline,
          label: 'Patient',
          value: Text(entry.label),
        ),
        if (entry.callStartedAt case final startedAt?)
          DetailRow(
            icon: Icons.schedule,
            label: 'Duration so far',
            value: ElapsedTime(startedAt, format: minutesAndSeconds),
          ),
      ],
    ),
    const SizedBox(height: 8),
    const Text(
      'This ends it for both people and cannot be undone.',
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 16),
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

/// The server's times for a completed call.
class CompletionSummary extends StatelessWidget {
  const CompletionSummary({super.key, required this.entry});
  final QueueEntry entry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FeedbackBanner(
          'Simulated consultation completed',
          kind: FeedbackKind.success,
        ),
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
              value: Text(callLength(entry.durationMinutes)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.popUntil(context, (page) => page.isFirst),
          child: const Text('Return to Queue'),
        ),
      ],
    );
  }
}

/// Time since the server started the call, updated every second. For
/// information only: the server records the real duration.
class ElapsedTime extends StatefulWidget {
  const ElapsedTime(this.startedAt, {super.key, required this.format});
  final DateTime startedAt;
  final String Function(Duration) format;

  @override
  State<ElapsedTime> createState() => _ElapsedTimeState();
}

class _ElapsedTimeState extends State<ElapsedTime> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(widget.startedAt);
    // The phone's clock can be slightly behind the server's.
    return Text(widget.format(elapsed.isNegative ? Duration.zero : elapsed));
  }
}
