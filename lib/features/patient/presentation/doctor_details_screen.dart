import 'package:flutter/material.dart';

import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../patient_feed.dart';
import 'doctor_listing_screen.dart';

/// The chosen doctor, and joining their queue. A patient who is already in the
/// queue is sent to it instead.
class DoctorDetailsScreen extends StatefulWidget {
  const DoctorDetailsScreen({
    super.key,
    required this.feed,
    required this.queue,
    required this.onQueue,
  });
  final PatientFeed feed;
  final QueueService queue;

  /// Leaves this page and shows My Queue.
  final VoidCallback onQueue;

  @override
  State<DoctorDetailsScreen> createState() => _DoctorDetailsScreenState();
}

class _DoctorDetailsScreenState extends State<DoctorDetailsScreen>
    with QueueActions {
  bool _joined = false;

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_showQueueOnceJoined);
  }

  @override
  void dispose() {
    widget.feed.removeListener(_showQueueOnceJoined);
    super.dispose();
  }

  Future<void> _join() async {
    _joined = await run(widget.queue.joinQueue);
    if (!mounted) return;
    setState(() {});
    _showQueueOnceJoined();
  }

  // Waits for the entry too, so My Queue never opens empty.
  void _showQueueOnceJoined() {
    if (!_joined || widget.feed.entryId == null) return;
    _joined = false;
    widget.onQueue();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return TeleQueueScaffold(
      title: 'Doctor Details',
      children: [
        const SizedBox(height: 16),
        const Center(child: DoctorAvatar(radius: 44)),
        const SizedBox(height: 16),
        Text(
          '$doctorName — Demo Doctor',
          textAlign: TextAlign.center,
          style: text.titleLarge,
        ),
        const Text('$doctorSpecialty (simulated)', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        ListenableBuilder(
          listenable: widget.feed,
          builder: (context, _) {
            final feed = widget.feed;
            if (!feed.isReady && !_joined) {
              return QueueLoading(failed: feed.failed);
            }
            final isJoining = busy || _joined;
            if (feed.entryId != null && !isJoining) {
              return FilledButton(
                onPressed: widget.onQueue,
                child: const Text('Go to My Queue'),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!feed.hasLiveSummary) const OfflineNotice(),
                DetailRow(
                  icon: Icons.groups_outlined,
                  label: 'Patients waiting',
                  value: Text(waitingPreview(feed)),
                ),
                DetailRow(
                  icon: Icons.schedule,
                  label: 'Estimated wait',
                  value: Text(waitPreview(feed)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'The estimate may change. This test queue does not provide '
                  'medical treatment.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: isJoining ? null : _join,
                  child: BusyLabel('Join Queue', busy: isJoining),
                ),
              ],
            );
          },
        ),
        ...errorNotice,
      ],
    );
  }
}
