import 'package:flutter/material.dart';

import '../../../core/widgets/profile_tab.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../../../services/video_service.dart';
import '../../evaluation/presentation/analytics_screen.dart';
import '../doctor_feed.dart';
import 'completed_calls.dart';
import 'doctor_home.dart';
import 'doctor_queue.dart';
import 'doctor_reviews.dart';

const _homeTab = 0, _queueTab = 1;

/// The doctor's four tabs, all showing the same live queue.
class DoctorShell extends StatefulWidget {
  const DoctorShell({
    super.key,
    required this.queue,
    required this.priority,
    required this.video,
    required this.onSignOut,
  });
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final VoidCallback onSignOut;

  @override
  State<DoctorShell> createState() => _DoctorShellState();
}

class _DoctorShellState extends State<DoctorShell> {
  late final _feed = DoctorFeed(widget.queue, widget.priority);
  int _tab = _homeTab;

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  void _show(int tab) => setState(() => _tab = tab);

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _feed,
    builder: (context, _) => TeleQueueShell(
      selected: _tab,
      onSelected: _show,
      trailing: _feed.isReady && !_feed.isLive
          ? const StatusChip.connection(isLive: false)
          : null,
      tabs: [
        ShellTab(
          label: 'Home',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home,
          body: DoctorHome(
            feed: _feed,
            onQueue: () => _show(_queueTab),
            onReviews: () => _open(
              DoctorReviewsScreen(feed: _feed, priority: widget.priority),
            ),
            onAnalytics: () => _open(const AnalyticsScreen()),
          ),
        ),
        ShellTab(
          label: 'Queue',
          title: 'Queue Management',
          icon: Icons.list_alt_outlined,
          selectedIcon: Icons.list_alt,
          body: DoctorQueue(
            feed: _feed,
            queue: widget.queue,
            video: widget.video,
          ),
        ),
        ShellTab(
          label: 'History',
          title: 'Consultation History',
          icon: Icons.history,
          selectedIcon: Icons.history,
          body: PageBody(children: [CompletedCalls(queue: widget.queue)]),
        ),
        ShellTab(
          label: 'Profile',
          title: 'Profile',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          body: ProfileTab(name: 'Test Doctor', onSignOut: widget.onSignOut),
        ),
      ],
    ),
  );
}
