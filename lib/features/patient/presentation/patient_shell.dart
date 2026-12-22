import 'package:flutter/material.dart';

import '../../../core/widgets/profile_tab.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../../../services/video_service.dart';
import '../../consultation/presentation/video_call_screen.dart';
import '../patient_feed.dart';
import 'doctor_details_screen.dart';
import 'doctor_listing_screen.dart';
import 'emergency_help.dart';
import 'my_queue.dart';
import 'patient_home.dart';
import 'priority_review_screen.dart';

const _homeTab = 0, _queueTab = 1;

/// The patient's three tabs, all showing the same live queue entry.
class PatientShell extends StatefulWidget {
  const PatientShell({
    super.key,
    required this.uid,
    required this.queue,
    required this.priority,
    required this.video,
    required this.onSignOut,
  });
  final String uid;
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final VoidCallback onSignOut;

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  late final _feed = PatientFeed(widget.queue, widget.uid);
  int _tab = _homeTab;

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  void _show(int tab) => setState(() => _tab = tab);

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  void _openDoctors() =>
      _open(DoctorListingScreen(feed: _feed, onDoctor: _openDoctor));

  void _openDoctor() => _open(
    DoctorDetailsScreen(
      feed: _feed,
      queue: widget.queue,
      onQueue: () {
        Navigator.popUntil(context, (page) => page.isFirst);
        _showQueue();
      },
    ),
  );

  void _openPriorityReview() => _open(
    PriorityReviewScreen(
      entryId: _feed.entryId!,
      queue: widget.queue,
      priority: widget.priority,
    ),
  );

  void _openVideo() => _open(
    VideoCallScreen(
      entryId: _feed.entryId!,
      queue: widget.queue,
      video: widget.video,
      isDoctor: false,
    ),
  );

  void _openHelp() => _open(EmergencyHelpScreen(onQueue: _showQueue));
  void _showQueue() => _show(_queueTab);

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
          body: PatientHome(
            feed: _feed,
            onDoctors: _openDoctors,
            onQueue: _showQueue,
            onHelp: _openHelp,
          ),
        ),
        ShellTab(
          label: 'Queue',
          title: 'My Queue',
          icon: Icons.list_alt_outlined,
          selectedIcon: Icons.list_alt,
          body: PageBody(
            children: [
              if (_feed.isReady)
                MyQueue(
                  feed: _feed,
                  queue: widget.queue,
                  priority: widget.priority,
                  onDoctors: _openDoctors,
                  onPriorityReview: _openPriorityReview,
                  onVideo: _openVideo,
                )
              else
                QueueLoading(failed: _feed.failed),
              // Outside the live content, so it is there even while loading.
              TextButton.icon(
                onPressed: _openHelp,
                icon: const Icon(Icons.emergency_outlined),
                label: const Text('Emergency Help'),
              ),
            ],
          ),
        ),
        ShellTab(
          label: 'Profile',
          title: 'Profile',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          body: ProfileTab(
            name: 'Test Patient',
            alias: _feed.entry?.label,
            onSignOut: widget.onSignOut,
          ),
        ),
      ],
    ),
  );
}
