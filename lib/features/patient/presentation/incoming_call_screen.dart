import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/pulse_dot.dart';
import '../../../services/ringer.dart';
import '../patient_feed.dart';
import 'doctor_listing_screen.dart';

/// Shown over any page when the doctor calls. It closes itself if the call
/// ends first. Not Now only hides it, and the consultation goes on.
class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({
    super.key,
    required this.feed,
    required this.onJoin,
    required this.onLater,
  });
  final PatientFeed feed;
  final VoidCallback onJoin;
  final VoidCallback onLater;

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  late final _entryId = widget.feed.entryId;

  /// The page stays when the ringing gives up.
  late final Timer _ringLimit;

  @override
  void initState() {
    super.initState();
    Ringer.start();
    _ringLimit = Timer(const Duration(minutes: 1), Ringer.stop);
    widget.feed.addListener(_onFeed);
  }

  @override
  void dispose() {
    _stopRinging();
    widget.feed.removeListener(_onFeed);
    super.dispose();
  }

  void _stopRinging() {
    _ringLimit.cancel();
    Ringer.stop();
  }

  /// Falls silent at the tap, not after the page has slid away.
  void _answer(VoidCallback next) {
    _stopRinging();
    next();
  }

  void _onFeed() {
    final feed = widget.feed;
    // A lost connection says nothing about the call, so only a confirmed
    // change closes this.
    final isOver = feed.isLive && (feed.entryId != _entryId || !feed.isInCall);
    if (isOver && (ModalRoute.of(context)?.isCurrent ?? false)) {
      _stopRinging();
      Navigator.pop(context);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isLive = widget.feed.isLive;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: brandGradient),
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const _RingingAvatar(),
                          const SizedBox(height: 16),
                          Text(
                            doctorName,
                            textAlign: TextAlign.center,
                            style: text.headlineMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            liveRegion: true, // read aloud when it appears
                            child: Text(
                              isLive
                                  ? 'Incoming video call'
                                  : 'Reconnecting...',
                              textAlign: TextAlign.center,
                              style: text.bodyLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white),
                              minimumSize: const Size(64, 56),
                            ),
                            onPressed: () => _answer(widget.onLater),
                            child: const Text(
                              'Not Now',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primaryDark,
                              disabledBackgroundColor: AppColors.border,
                              disabledForegroundColor: AppColors.textSecondary,
                              backgroundBuilder: (context, states, child) =>
                                  child!,
                              minimumSize: const Size(64, 56),
                            ),
                            onPressed: isLive
                                ? () => _answer(widget.onJoin)
                                : null,
                            icon: const Icon(Icons.videocam),
                            label: const Text(
                              'Join Video',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The doctor's picture with rings spreading from it. The rings stay still when
/// the phone is set to reduce motion.
class _RingingAvatar extends StatelessWidget {
  const _RingingAvatar();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 208,
    child: Repeating(
      still: 0.4,
      builder: (progress) => CustomPaint(
        painter: _RingsPainter(progress),
        child: const Center(
          // The picture stands still, so only the rings are drawn again.
          child: RepaintBoundary(child: DoctorAvatar(radius: 52)),
        ),
      ),
    ),
  );
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.progress) : super(repaint: progress);
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    const inner = 52.0;
    final outer = size.shortestSide / 2;
    for (final offset in const [0.0, 0.5]) {
      final spread = (progress.value + offset) % 1;
      canvas.drawCircle(
        size.center(Offset.zero),
        inner + (outer - inner) * spread,
        Paint()..color = Colors.white.withValues(alpha: 0.3 * (1 - spread)),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.progress != progress;
}
