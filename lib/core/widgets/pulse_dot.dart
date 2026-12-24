import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Runs an animation over and over, redrawing only itself. It stands at [still] when the phone is set
/// to reduce motion, or when [isMoving] is false.
class Repeating extends StatefulWidget {
  const Repeating({
    super.key,
    this.isMoving = true,
    required this.still,
    required this.builder,
  });
  final bool isMoving;
  final double still;
  final Widget Function(Animation<double> progress) builder;

  @override
  State<Repeating> createState() => _RepeatingState();
}

class _RepeatingState extends State<Repeating>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(Repeating oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final isStill =
        !widget.isMoving ||
        MediaQuery.disableAnimationsOf(context) ||
        View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;
    if (isStill) {
      _progress.value = widget.still;
    } else if (!_progress.isAnimating) {
      _progress.repeat();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: widget.builder(_progress));
}

/// Beats green while the numbers beside it are live. Grey and still while they
/// may be out of date, which the page also says in words.
class PulseDot extends StatelessWidget {
  const PulseDot({super.key, required this.isLive});
  final bool isLive;

  @override
  Widget build(BuildContext context) => Repeating(
    isMoving: isLive,
    still: 0,
    builder: (progress) => CustomPaint(
      size: const Size.square(18),
      painter: _DotPainter(
        progress,
        isLive ? AppColors.success : AppColors.textSecondary,
      ),
    ),
  );
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.progress, this.color) : super(repaint: progress);
  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final spread = Curves.easeOut.transform(progress.value);
    canvas
      ..drawCircle(
        centre,
        4 + 5 * spread,
        Paint()..color = color.withValues(alpha: 0.4 * (1 - spread)),
      )
      ..drawCircle(centre, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DotPainter old) =>
      old.progress != progress || old.color != color;
}
