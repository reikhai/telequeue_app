import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../../../services/video_service.dart';
import '../../doctor/presentation/complete_consultation.dart';

/// The simulated video room. Hanging up, by either person, completes the
/// consultation. Losing the connection or going back does not.
class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({
    super.key,
    required this.entryId,
    required this.queue,
    required this.video,
    required this.isDoctor,
    this.onSampleMc,
  });
  final String entryId;
  final QueueService queue;
  final VideoService video;

  /// For display only. The server checks the role for every action.
  final bool isDoctor;

  /// Doctor only: opens the sample certificate after the call.
  final ValueChanged<QueueEntry>? onSampleMc;

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> with QueueActions {
  late final VideoSession _session = widget.video.open(widget.entryId);
  late final StreamSubscription<Live<QueueEntry?>> _entry;
  QueueEntry? _latest;
  bool _isLive = false;

  /// The server accepted the completion; its result is on the way.
  bool _ending = false;
  bool _completed = false;
  bool _isMarking = false;
  Timer? _markAgain;

  @override
  void initState() {
    super.initState();
    _session
      ..addListener(_startClock)
      ..connect();
    // The database, not the video connection, says when the call is over.
    _entry = widget.queue.myEntry(widget.entryId).listen((live) {
      final entry = live.value;
      if (entry == null || _completed) return;
      setState(() {
        _latest = entry;
        _isLive = live.isLive;
        _completed = entry.state == 'COMPLETED';
      });
      if (_completed) {
        _session.leave();
      } else {
        _startClock();
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _markAgain?.cancel();
    _entry.cancel();
    _session.dispose();
    super.dispose();
  }

  /// Has the server start the clock once both are here. Either phone may ask
  /// first, and it asks again until the saved time arrives.
  Future<void> _startClock() async {
    bool isNeeded() =>
        mounted &&
        _session.status == VideoStatus.connected &&
        _session.otherJoined &&
        _latest?.state == 'IN_CALL' &&
        _latest?.callConnectedAt == null;
    if (_isMarking || !isNeeded()) return;
    _isMarking = true;
    try {
      await widget.video.markConnected(widget.entryId);
    } catch (_) {
      // Only the clock is missing. The call goes on.
    }
    _markAgain = Timer(const Duration(seconds: 2), () {
      _isMarking = false;
      _startClock();
    });
  }

  bool get _isEnding => busy || _ending;
  bool get _canEnd => !_isEnding && _isLive && _latest?.state == 'IN_CALL';

  /// Ends the call at once, for both. The result replaces the video when the
  /// server confirms it.
  Future<void> _complete() async {
    final done = await run(widget.queue.completeCall);
    if (done && mounted) setState(() => _ending = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_completed) {
      return TeleQueueScaffold(
        title: widget.isDoctor ? 'Complete Consultation' : 'Consultation',
        children: [
          if (widget.onSampleMc case final onSampleMc?)
            CompletionSummary(entry: _latest!, onSampleMc: onSampleMc)
          else ...[
            const CompletedIntro(),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Return to Queue'),
            ),
          ],
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Consultation')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _session,
          builder: (context, _) => LayoutBuilder(
            builder: (context, size) {
              final video = Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _video(),
              );
              final panel = SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _panel(),
              );
              // Side by side in landscape, so the picture stays large.
              return size.maxWidth > size.maxHeight
                  ? Row(
                      children: [
                        Expanded(child: video),
                        SizedBox(width: size.maxWidth * 0.38, child: panel),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: video),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: size.maxHeight * 0.45,
                          ),
                          child: panel,
                        ),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }

  bool get _isInRoom =>
      _session.status == VideoStatus.connected ||
      _session.status == VideoStatus.reconnecting;

  Widget _video() {
    final remote = _isInRoom ? _session.buildRemoteVideo() : null;
    final local = _isInRoom ? _session.buildLocalVideo() : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: ColoredBox(
        color: AppColors.videoBackground,
        child: Stack(
          children: [
            Positioned.fill(
              child:
                  remote ??
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _NoPicture(
                        isDoctor: widget.isDoctor,
                        text: switch (_session.status) {
                          VideoStatus.connecting =>
                            'Connecting to the video...',
                          VideoStatus.failed || VideoStatus.lost => 'No video',
                          _ when _session.otherJoined =>
                            'The other participant\'s camera is off',
                          _ => 'Waiting for other participant',
                        },
                      ),
                    ),
                  ),
            ),
            if (_latest?.callConnectedAt case final startedAt?)
              Positioned(
                left: 12,
                top: 12,
                child: _OnVideo(ElapsedTime(startedAt, format: _clock)),
              ),
            if (local != null)
              Positioned(
                right: 12,
                top: 12,
                width: 84,
                height: 112,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                    borderRadius: BorderRadius.circular(cornerRadius),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(cornerRadius),
                    child: local,
                  ),
                ),
              ),
            Positioned(left: 0, right: 0, bottom: 16, child: _controls()),
          ],
        ),
      ),
    );
  }

  static String _clock(Duration time) => [
    time.inHours,
    time.inMinutes % 60,
    time.inSeconds % 60,
  ].map((part) => '$part'.padLeft(2, '0')).join(':');

  Widget _panel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...switch (_session.status) {
        VideoStatus.connecting => const <Widget>[],
        VideoStatus.failed => _problem(
          'Video access unavailable',
          _session.error ?? 'Please try again.',
          'Try Again',
        ),
        VideoStatus.lost => _problem(
          'Connection lost; consultation still active',
          'You have not lost your place in the call.',
          'Reconnect',
        ),
        VideoStatus.reconnecting => const [
          FeedbackBanner(
            'Connection problem. Reconnecting...',
            kind: FeedbackKind.warning,
          ),
        ],
        VideoStatus.connected => const [
          Text(
            'Simulated consultation in progress',
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 12),
        ],
      },
      if (_isInRoom && _session.deviceError != null)
        FeedbackBanner(_session.deviceError!, kind: FeedbackKind.error),
      if (widget.isDoctor) ...[
        FilledButton(
          onPressed: _canEnd ? _complete : null,
          child: BusyLabel('Complete Consultation', busy: _isEnding),
        ),
        const SizedBox(height: 8),
      ],
      ...errorNotice,
      Text(
        _isEnding
            ? 'Ending the consultation...'
            : 'Hanging up ends the consultation for both.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );

  List<Widget> _problem(String title, String detail, String action) => [
    FeedbackBanner('$title\n$detail', kind: FeedbackKind.error),
    FilledButton(onPressed: _session.connect, child: Text(action)),
    const SizedBox(height: 12),
  ];

  Widget _controls() {
    final session = _session;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        if (_isInRoom) ...[
          _MediaButton(
            icon: session.cameraOn ? Icons.videocam : Icons.videocam_off,
            label: session.cameraOn ? 'Stop Camera' : 'Start Camera',
            onTap: () => session.setCamera(!session.cameraOn),
          ),
          _MediaButton(
            icon: session.microphoneOn ? Icons.mic : Icons.mic_off,
            label: session.microphoneOn ? 'Mute' : 'Unmute',
            onTap: () => session.setMicrophone(!session.microphoneOn),
          ),
          if (session.cameraOn)
            _MediaButton(
              icon: Icons.cameraswitch_outlined,
              label: 'Switch Camera',
              onTap: session.switchCamera,
            ),
        ],
        _MediaButton(
          icon: Icons.call_end,
          label: 'Hang Up',
          color: AppColors.leaveCall,
          onTap: _canEnd ? _complete : null,
        ),
      ],
    );
  }
}

/// Stands in for the other person's camera.
class _NoPicture extends StatelessWidget {
  const _NoPicture({required this.isDoctor, required this.text});

  /// Whether this phone is the doctor's, so the other person is the patient.
  final bool isDoctor;
  final String text;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: isDoctor
              ? const IconBadge(Icons.person, size: 104)
              : const DoctorAvatar(radius: 52),
        ),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white),
        ),
      ],
    ),
  );
}

/// A square control on the picture. Its name is read aloud, and shown on a
/// long press.
class _MediaButton extends StatelessWidget {
  const _MediaButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AppColors.videoControl,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      disabledBackgroundColor: AppColors.videoControl,
      disabledForegroundColor: Colors.white54,
      fixedSize: const Size.square(54),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cornerRadius),
      ),
    ),
  );
}

/// White text that stays readable over any picture.
class _OnVideo extends StatelessWidget {
  const _OnVideo(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.videoControl,
      borderRadius: BorderRadius.circular(cornerRadius),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(
        color: Colors.white,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
      child: child,
    ),
  );
}
