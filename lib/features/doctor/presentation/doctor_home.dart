import 'package:flutter/material.dart';

import '../../../core/widgets/bottom_sheets.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/home_hero.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/spinner.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../doctor_feed.dart';

class DoctorHome extends StatefulWidget {
  const DoctorHome({
    super.key,
    required this.feed,
    required this.queue,
    required this.onQueue,
    required this.onReviews,
    required this.onAnalytics,
  });
  final DoctorFeed feed;
  final QueueService queue;
  final VoidCallback onQueue;
  final VoidCallback onReviews;
  final VoidCallback onAnalytics;

  @override
  State<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends State<DoctorHome> with QueueActions {
  DoctorFeed get feed => widget.feed;

  Future<void> _changeStatus() async {
    if (feed.activeEntryId != null) {
      return showInfo(
        context,
        title: 'You are in a call',
        message: 'Complete the consultation before going offline.',
      );
    }
    final goOnline = !feed.isOnline;
    final confirmed = await confirm(
      context,
      title: goOnline ? 'Go online?' : 'Go offline?',
      message: goOnline
          ? 'Patients can join, and you can call the next one.'
          : 'Waiting patients keep their place. No one new can join, and you '
                'cannot call until you are back online.',
      confirmLabel: goOnline ? 'Go Online' : 'Go Offline',
      cancelLabel: goOnline ? 'Stay Offline' : 'Stay Online',
      isDanger: !goOnline,
    );
    if (confirmed && mounted) await run(() => widget.queue.setOnline(goOnline));
  }

  Widget? get _status => !feed.isReady
      ? null
      : !feed.isLive
      ? const StatusChip.connection(isLive: false)
      : busy
      ? const Padding(padding: EdgeInsets.all(14), child: Spinner(radius: 10))
      : Semantics(
          button: true,
          child: InkWell(
            onTap: _changeStatus,
            borderRadius: BorderRadius.circular(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: StatusChip.doctor(
                  isOnline: feed.isOnline,
                  hasMenu: true,
                ),
              ),
            ),
          ),
        );

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Greeting(
        title: 'Hello, Test Doctor',
        subtitle: 'Your simulated clinic',
        trailing: _status,
      ),
      ...errorNotice,
      if (!feed.isReady)
        QueueLoading(failed: feed.failed, onRetry: feed.retry)
      else ...[
        if (!feed.isLive) const OfflineNotice(),
        HomeHero(
          title: 'Queue Management',
          subtitle:
              '${feed.activeEntryId == null ? '' : 'In call · '}'
              '${feed.waiting.length} waiting',
          action: 'Open Queue',
          onTap: widget.onQueue,
        ),
        const SectionTitle('Tools'),
        FeatureGrid(
          tiles: [
            FeatureTile(
              icon: Icons.verified_user_outlined,
              title: 'Priority Review',
              subtitle: '${feed.withReview('PENDING').length} to decide',
              onTap: widget.onReviews,
            ),
            FeatureTile(
              icon: Icons.bar_chart,
              title: 'Analytics',
              onTap: widget.onAnalytics,
            ),
          ],
        ),
      ],
    ],
  );
}
