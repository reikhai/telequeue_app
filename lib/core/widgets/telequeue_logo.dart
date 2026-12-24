import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A white heart with a pulse line across it, for a purple background. The app
/// icon and the launch screen show the same one: see `tools/make_app_icon.py`.
class TeleQueueLogo extends StatelessWidget {
  const TeleQueueLogo({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.favorite, size: size, color: Colors.white),
        CustomPaint(
          size: Size(size * 32 / 44, size * 17 / 44),
          painter: const _PulsePainter(),
        ),
      ],
    ),
  );
}

class _PulsePainter extends CustomPainter {
  const _PulsePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const points = [
      (0.0, 0.5),
      (0.28, 0.5),
      (0.38, 0.2),
      (0.5, 0.9),
      (0.6, 0.35),
      (0.68, 0.5),
      (1.0, 0.5),
    ];
    final path = Path();
    for (final (i, (x, y)) in points.indexed) {
      i == 0
          ? path.moveTo(x * size.width, y * size.height)
          : path.lineTo(x * size.width, y * size.height);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.075
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PulsePainter old) => false;
}
