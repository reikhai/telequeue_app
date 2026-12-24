import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// What tells one drawn doctor from another. None is a real person.
enum DoctorLook {
  a(Color(0xFFF6C9A8), Color(0xFFE5AE8A), Color(0xFF2C2147), Color(0xFF55C2B5)),
  b(
    Color(0xFFD9A07A),
    Color(0xFFC48860),
    Color(0xFF3A2618),
    Color(0xFF5B8DEF),
    hasLongHair: true,
  ),
  c(Color(0xFFFAD7BD), Color(0xFFE9BC9C), Color(0xFF8A8494), Color(0xFFE58A6B));

  const DoctorLook(
    this.skin,
    this.skinShade,
    this.hair,
    this.scrubs, {
    this.hasLongHair = false,
  });
  final Color skin;
  final Color skinShade;
  final Color hair;
  final Color scrubs;
  final bool hasLongHair;
}

/// A drawn doctor. Decoration only: screen readers skip it.
class DoctorIllustration extends StatelessWidget {
  const DoctorIllustration({
    super.key,
    required this.width,
    this.look = DoctorLook.a,
    this.hasBackdrop = true,
  });
  final double width;
  final DoctorLook look;

  /// The pale circle and crosses, for a purple background.
  final bool hasBackdrop;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(width),
      painter: _Doctor(look, hasBackdrop),
    ),
  );
}

/// A drawn doctor in a circle. Grey when not available.
class DoctorAvatar extends StatelessWidget {
  const DoctorAvatar({
    super.key,
    required this.radius,
    this.look = DoctorLook.a,
    this.isEnabled = true,
  });
  final double radius;
  final DoctorLook look;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final picture = ColoredBox(
      color: AppColors.wave,
      // Closer, so that the face fills the circle.
      child: Transform.scale(
        scale: 1.25,
        alignment: const Alignment(0, -0.4),
        child: DoctorIllustration(
          width: radius * 2,
          look: look,
          hasBackdrop: false,
        ),
      ),
    );
    return ClipOval(
      child: isEnabled
          ? picture
          : Opacity(
              opacity: 0.6,
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Colors.grey,
                  BlendMode.saturation,
                ),
                child: picture,
              ),
            ),
    );
  }
}

class _Doctor extends CustomPainter {
  const _Doctor(this.look, this.hasBackdrop);
  final DoctorLook look;
  final bool hasBackdrop;

  static const _coatShade = Color(0xFFE3DAF7);

  /// Drawn on a 200 by 200 grid, with the feet of the coat on the bottom edge.
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    final fill = Paint();
    void shape(Path path, Color color) =>
        canvas.drawPath(path, fill..color = color);
    void line(Path path, Color color, double width) => canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    void cross(Offset at, double arm, Color color) => line(
      Path()
        ..moveTo(at.dx - arm, at.dy)
        ..lineTo(at.dx + arm, at.dy)
        ..moveTo(at.dx, at.dy - arm)
        ..lineTo(at.dx, at.dy + arm),
      color,
      arm * 0.75,
    );

    if (hasBackdrop) {
      canvas.drawCircle(
        const Offset(100, 108),
        88,
        fill..color = Colors.white.withValues(alpha: 0.16),
      );
      cross(const Offset(22, 48), 8, Colors.white.withValues(alpha: 0.7));
      cross(const Offset(182, 78), 6, Colors.white.withValues(alpha: 0.5));
    }

    // Hair behind the head.
    shape(
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            look.hasLongHair ? 56 : 62,
            24,
            look.hasLongHair ? 144 : 138,
            look.hasLongHair ? 156 : 118,
          ),
          const Radius.circular(38),
        ),
      ),
      look.hair,
    );

    // Coat, then the scrubs and neck in its opening.
    shape(
      Path()
        ..moveTo(22, 200)
        ..cubicTo(22, 158, 36, 140, 78, 130)
        ..lineTo(122, 130)
        ..cubicTo(164, 140, 178, 158, 178, 200)
        ..close(),
      Colors.white,
    );
    shape(
      Path()
        ..moveTo(78, 129)
        ..lineTo(122, 129)
        ..lineTo(112, 200)
        ..lineTo(88, 200)
        ..close(),
      look.scrubs,
    );
    shape(
      Path()
        ..moveTo(86, 100)
        ..lineTo(114, 100)
        ..lineTo(116, 130)
        ..lineTo(100, 150)
        ..lineTo(84, 130)
        ..close(),
      look.skinShade,
    );
    // Lapels, sleeves and pocket.
    for (final side in [-1.0, 1.0]) {
      double x(double fromCentre) => 100 + side * fromCentre;
      shape(
        Path()
          ..moveTo(x(18), 126)
          ..lineTo(x(34), 134)
          ..lineTo(x(38), 158)
          ..lineTo(x(27), 160)
          ..lineTo(x(12), 200)
          ..close(),
        _coatShade,
      );
      line(
        Path()
          ..moveTo(x(52), 170)
          ..lineTo(x(54), 200),
        _coatShade,
        3,
      );
    }

    // Head.
    canvas
      ..drawCircle(const Offset(68, 80), 7, fill..color = look.skinShade)
      ..drawCircle(const Offset(132, 80), 7, fill..color = look.skinShade)
      ..drawOval(
        const Rect.fromLTRB(69, 38, 131, 116),
        fill..color = look.skin,
      );
    // Fringe.
    shape(
      Path()
        ..moveTo(66, 76)
        ..cubicTo(62, 34, 84, 22, 102, 24)
        ..cubicTo(128, 26, 138, 46, 134, 76)
        ..cubicTo(130, 62, 122, 54, 112, 50)
        ..cubicTo(100, 60, 78, 58, 66, 76)
        ..close(),
      look.hair,
    );
    // Face.
    canvas
      ..drawCircle(const Offset(87, 80), 3.2, fill..color = look.hair)
      ..drawCircle(const Offset(113, 80), 3.2, fill..color = look.hair)
      ..drawCircle(
        const Offset(80, 91),
        5,
        fill..color = const Color(0x40E8705F),
      )
      ..drawCircle(const Offset(120, 91), 5, fill);
    line(
      Path()
        ..moveTo(91, 95)
        ..quadraticBezierTo(100, 103, 109, 95),
      const Color(0xFFB4594B),
      2.6,
    );

    // Stethoscope.
    line(
      Path()
        ..moveTo(76, 131)
        ..cubicTo(72, 168, 92, 172, 96, 172)
        ..moveTo(124, 131)
        ..cubicTo(128, 160, 122, 168, 126, 178),
      AppColors.textPrimary,
      3.6,
    );
    canvas
      ..drawCircle(
        const Offset(127, 184),
        8,
        fill..color = AppColors.textPrimary,
      )
      ..drawCircle(const Offset(127, 184), 4, fill..color = AppColors.wave)
      ..drawCircle(
        const Offset(97, 172),
        4,
        fill..color = AppColors.textPrimary,
      );
  }

  @override
  bool shouldRepaint(_Doctor old) =>
      old.look != look || old.hasBackdrop != hasBackdrop;
}
