import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/queue_service.dart';

/// The latest completed test calls: alias, end time and length only. Each opens
/// its sample certificate.
class CompletedCalls extends StatefulWidget {
  const CompletedCalls({
    super.key,
    required this.queue,
    required this.onSampleMc,
  });
  final QueueService queue;
  final ValueChanged<QueueEntry> onSampleMc;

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
          const PageIntro(
            picture: IconBadge(Icons.history, size: 96),
            title: 'No completed consultations yet.',
          )
        else
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Tap a consultation for its sample MC.'),
          ),
        for (final call in live.value)
          _CallTile(
            call,
            () => widget.onSampleMc(call),
            key: ValueKey(call.id),
          ),
      ],
    ),
  );
}

class _CallTile extends StatelessWidget {
  const _CallTile(this.call, this.onTap, {super.key});
  final QueueEntry call;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TeleQueueCard(
      onTap: onTap,
      child: Row(
        children: [
          const IconBadge(Icons.check, size: 44),
          const SizedBox(width: 12),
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
                Text(
                  callLength(call.talkMinutes),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.primary),
        ],
      ),
    );
  }
}

String dateAndTime(BuildContext context, DateTime time) =>
    '${MaterialLocalizations.of(context).formatMediumDate(time)}, '
    '${TimeOfDay.fromDateTime(time).format(context)}';

/// How long both people were connected, such as "07 min 24 sec".
String callLength(double? minutes) => minutes == null
    ? 'Not connected'
    : minutesAndSeconds(Duration(milliseconds: (minutes * 60000).round()));

String minutesAndSeconds(Duration time) =>
    '${'${time.inMinutes}'.padLeft(2, '0')} min '
    '${'${time.inSeconds % 60}'.padLeft(2, '0')} sec';
