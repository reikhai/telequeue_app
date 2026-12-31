import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/profile_tab.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../core/widgets/top_banner.dart';
import '../../../services/priority_service.dart';
import '../../../services/queue_service.dart';
import '../../../services/sample_mc_service.dart';
import '../../../services/video_service.dart';
import '../../consultation/presentation/video_call_screen.dart';
import '../patient_feed.dart';
import '../queue_change_text.dart';
import 'call_banner.dart';
import 'doctor_details_screen.dart';
import 'doctor_listing_screen.dart';
import 'emergency_help.dart';
import 'incoming_call_screen.dart';
import 'my_queue.dart';
import 'my_sample_certificates_screen.dart';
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
    required this.sampleMc,
    required this.onSignOut,
  });
  final String uid;
  final QueueService queue;
  final PriorityService priority;
  final VideoService video;
  final SampleMcService sampleMc;
  final VoidCallback onSignOut;

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  late final _feed = PatientFeed(widget.queue, widget.uid);
  int _tab = _homeTab;

  /// The call already announced, so leaving the video does not ring again.
  String? _announcedEntryId;

  final _banner = TopBanner();

  /// The entry being followed and its latest change already known.
  String? _followedEntryId;
  int _knownChange = 0;

  @override
  void initState() {
    super.initState();
    _feed.addListener(_announceCall);
    _feed.addListener(_announceChange);
  }

  @override
  void dispose() {
    _banner.hide();
    _feed.dispose();
    super.dispose();
  }

  /// Tells a waiting patient, on any page, that their place or wait changed.
  void _announceChange() {
    if (!_feed.isLive) return;
    if (!_feed.isWaiting) return _banner.hide();
    final change = _feed.entry!.lastChange;
    final sequence = change?.eventSequence ?? 0;
    // A change from before the app was opened is not news. My Queue shows it.
    final isNews = _feed.entryId == _followedEntryId && sequence > _knownChange;
    _followedEntryId = _feed.entryId;
    _knownChange = sequence;
    if (!isNews || change == null) return;
    _banner.show(
      context,
      icon: change.placesMoved == 0
          ? Icons.schedule
          : change.isBetter
          ? Icons.arrow_upward
          : Icons.arrow_downward,
      color: change.isBetter ? AppColors.success : AppColors.warning,
      title: change.title,
      message: change.message,
      onTap: () {
        Navigator.popUntil(context, (route) => route.isFirst);
        _showQueue();
      },
    );
  }

  /// Shows an incoming call once, when the server confirms the doctor called.
  void _announceCall() {
    if (!_feed.isLive || !_feed.isInCall) return;
    if (_feed.entryId == _announcedEntryId) return;
    _announcedEntryId = _feed.entryId;
    // An open question, such as leaving the queue, no longer applies.
    Navigator.popUntil(context, (route) => route is PageRoute);
    _showQueue();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => IncomingCallScreen(
          feed: _feed,
          onJoin: _joinCall,
          // Where the banner and My Queue still offer the call.
          onLater: () => Navigator.popUntil(context, (route) => route.isFirst),
        ),
      ),
    );
  }

  /// Goes back to My Queue first, so that is where the video returns to.
  void _joinCall() {
    Navigator.popUntil(context, (route) => route.isFirst);
    _openVideo();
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

  void _openCertificates() => _open(
    MySampleCertificatesScreen(uid: widget.uid, sampleMc: widget.sampleMc),
  );

  void _openHelp() => _open(EmergencyHelpScreen(onQueue: _showQueue));
  void _showQueue() => _show(_queueTab);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _feed,
    builder: (context, _) => TeleQueueShell(
      selected: _tab,
      onSelected: _show,
      banner: _feed.isInCall
          ? CallBanner(onJoin: _feed.isLive ? _openVideo : null)
          : null,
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
            onCertificates: _openCertificates,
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
                QueueLoading(
                  failed: _feed.failed,
                  note: ' If you are in the queue, you keep your place.',
                  onRetry: _feed.retry,
                ),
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
