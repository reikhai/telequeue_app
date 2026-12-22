import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../../../services/video_service.dart';
import '../../doctor/presentation/complete_consultation.dart';

/// The simulated video room. Leaving this page only leaves the media; only the
/// doctor's Complete Consultation ends the call.
class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({
    super.key,
    required this.entryId,
    required this.queue,
    required this.video,
    required this.isDoctor,
  });
  final String entryId;
  final QueueService queue;
  final VideoService video;

  /// For display only. The server checks the role for every action.
  final bool isDoctor;

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  late final VideoSession _session = widget.video.open(widget.entryId);
  late final StreamSubscription<Live<QueueEntry?>> _entry;
  QueueEntry? _latest;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _session.connect();
    // The database, not the video connection, says when the call is over.
    _entry = widget.queue.myEntry(widget.entryId).listen((live) {
      final entry = live.value;
      if (entry == null || _completed) return;
      setState(() {
        _latest = entry;
        _completed = entry.state == 'COMPLETED';
      });
      if (_completed) _session.leave();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _entry.cancel();
    _session.dispose();
    super.dispose();
  }

  void _openCompletion() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => CompleteConsultationScreen(
        entryId: widget.entryId,
        queue: widget.queue,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_completed) {
      return TeleQueueScaffold(
        title: 'Consultation',
        children: [
          if (widget.isDoctor)
            CompletionSummary(entry: _latest!)
          else ...[
            const FeedbackBanner(
              'Simulated consultation completed',
              kind: FeedbackKind.success,
            ),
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
                      child: Text(
                        switch (_session.status) {
                          VideoStatus.connecting =>
                            'Connecting to the video...',
                          VideoStatus.failed || VideoStatus.lost => 'No video',
                          _ when _session.otherJoined =>
                            'The other participant\'s camera is off',
                          _ => 'Waiting for other participant',
                        },
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
            ),
            if (_latest?.callStartedAt case final startedAt?)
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
          onPressed: _openCompletion,
          child: const Text('Complete Consultation'),
        ),
        const SizedBox(height: 8),
      ],
      Text(
        'Leaving the video does not end the consultation.',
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
          label: 'Leave Video',
          color: AppColors.leaveCall,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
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
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon),
    style: IconButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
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
