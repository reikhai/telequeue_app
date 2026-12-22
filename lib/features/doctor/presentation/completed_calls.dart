import 'package:flutter/material.dart';

import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/queue_service.dart';

/// The latest completed test calls: alias, end time and length only.
class CompletedCalls extends StatefulWidget {
  const CompletedCalls({super.key, required this.queue});
  final QueueService queue;

  @override
  State<CompletedCalls> createState() => _CompletedCallsState();
}

class _CompletedCallsState extends State<CompletedCalls> {
  late final _calls = widget.queue.completedCalls();

  @override
  Widget build(BuildContext context) => LiveBuilder<List<QueueEntry>>(
    stream: _calls,
    isEmpty: (calls) => calls.isEmpty,
    builder: (context, live) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (live.value.isEmpty)
          const TeleQueueCard(child: Text('No completed consultations yet.')),
        for (final call in live.value)
          TeleQueueCard(
            key: ValueKey(call.id),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        call.label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        dateAndTime(context, call.callEndedAt!),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(callLength(call.durationMinutes)),
              ],
            ),
          ),
      ],
    ),
  );
}

String dateAndTime(BuildContext context, DateTime time) =>
    '${MaterialLocalizations.of(context).formatMediumDate(time)}, '
    '${TimeOfDay.fromDateTime(time).format(context)}';

/// A recorded length, such as "07 min 24 sec".
String callLength(double? minutes) => minutes == null
    ? '—'
    : minutesAndSeconds(Duration(milliseconds: (minutes * 60000).round()));

String minutesAndSeconds(Duration time) =>
    '${'${time.inMinutes}'.padLeft(2, '0')} min '
    '${'${time.inSeconds % 60}'.padLeft(2, '0')} sec';
