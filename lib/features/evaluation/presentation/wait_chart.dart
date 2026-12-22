import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/telequeue_card.dart';

String minutes(double value) => value.toStringAsFixed(1);

class WaitPoint {
  const WaitPoint({
    required this.entry,
    required this.actual,
    required this.fixed,
    required this.ema,
  });
  final String entry;
  final double actual;
  final double fixed;
  final double ema;
}

const _actualColor = AppColors.textPrimary;
const _fixedColor = Color(0xFFC26A00);
const _emaColor = AppColors.primary;

/// Actual waits against one method's forecasts, one point per patient. Touch
/// the chart to read a patient's values.
class WaitChart extends StatefulWidget {
  const WaitChart({super.key, required this.points, required this.showEma});
  final List<WaitPoint> points;

  /// Which forecast to draw beside the actual waits.
  final bool showEma;

  @override
  State<WaitChart> createState() => _WaitChartState();
}

class _WaitChartState extends State<WaitChart> {
  int? _selected;

  void _select(double x, double width) {
    final last = widget.points.length - 1;
    final plot = width - _ChartPainter.left - _ChartPainter.right;
    setState(
      () => _selected = ((x - _ChartPainter.left) / plot * last).round().clamp(
        0,
        last,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final points = widget.points;
    final chosen = _selected == null ? null : points[_selected!];
    return TeleQueueCard(
      heading: 'Waiting time (minutes)',
      icon: Icons.show_chart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              const _Key('Actual', _actualColor),
              widget.showEma
                  ? const _Key('EMA forecast', _emaColor)
                  : const _Key('Fixed forecast', _fixedColor),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            label:
                'Line chart of actual waits and forecasts for '
                '${points.length} patients. The values are under Details.',
            child: LayoutBuilder(
              builder: (context, size) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapDown: (d) => _select(d.localPosition.dx, size.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _select(d.localPosition.dx, size.maxWidth),
                child: CustomPaint(
                  size: Size(size.maxWidth, 200),
                  painter: _ChartPainter(
                    points,
                    _selected,
                    text.bodySmall!,
                    showEma: widget.showEma,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            chosen == null
                ? 'Touch the chart for values.'
                : '${chosen.entry}: actual ${minutes(chosen.actual)}, '
                      'fixed ${minutes(chosen.fixed)}, '
                      'EMA ${minutes(chosen.ema)}',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The chart's values, for reading exactly.
class WaitTable extends StatelessWidget {
  const WaitTable({super.key, required this.points});
  final List<WaitPoint> points;

  @override
  Widget build(BuildContext context) => Table(
    children: [
      for (final cells in [
        ['Patient', 'Actual', 'Fixed', 'EMA'],
        for (final point in points)
          [
            point.entry,
            minutes(point.actual),
            minutes(point.fixed),
            minutes(point.ema),
          ],
      ])
        TableRow(
          children: [
            for (final cell in cells)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(cell),
              ),
          ],
        ),
    ],
  );
}

class _Key extends StatelessWidget {
  const _Key(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 16, height: 3, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: const TextStyle(fontSize: 13))),
    ],
  );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(
    this.points,
    this.selected,
    this.labelStyle, {
    required this.showEma,
  });
  final bool showEma;
  final List<WaitPoint> points;
  final int? selected;
  final TextStyle labelStyle;

  static const left = 32.0, right = 12.0, _top = 8.0, _bottom = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final highest = points
        .expand((point) => [point.actual, point.fixed, point.ema])
        .reduce(max);
    // About four round steps, starting from zero.
    final step = [
      5,
      10,
      20,
      25,
      50,
      100,
    ].firstWhere((step) => highest / step <= 4, orElse: () => 200);
    final top = max(1, (highest / step).ceil()) * step;
    double x(int i) =>
        left + (size.width - left - right) * i / max(1, points.length - 1);
    double y(num value) =>
        size.height - _bottom - (size.height - _top - _bottom) * value / top;

    void label(String text, Offset at, {required bool centred}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: labelStyle.copyWith(fontSize: 11)),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        at -
            Offset(
              centred ? painter.width / 2 : painter.width,
              centred ? 0 : painter.height / 2,
            ),
      );
    }

    final grid = Paint()..color = AppColors.border;
    for (var value = 0; value <= top; value += step) {
      canvas.drawLine(
        Offset(left, y(value)),
        Offset(size.width - right, y(value)),
        grid,
      );
      label('$value', Offset(left - 8, y(value)), centred: false);
    }
    final every = (points.length / 6).ceil();
    for (var i = 0; i < points.length; i += every) {
      label(
        points[i].entry,
        Offset(x(i), size.height - _bottom + 6),
        centred: true,
      );
    }
    if (selected case final i?) {
      canvas.drawLine(
        Offset(x(i), _top),
        Offset(x(i), size.height - _bottom),
        Paint()..color = AppColors.textSecondary,
      );
    }

    for (final (color, valueOf) in <(Color, double Function(WaitPoint))>[
      (_actualColor, (point) => point.actual),
      showEma
          ? (_emaColor, (point) => point.ema)
          : (_fixedColor, (point) => point.fixed),
    ]) {
      final path = Path();
      for (final (i, point) in points.indexed) {
        final at = Offset(x(i), y(valueOf(point)));
        i == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      for (final (i, point) in points.indexed) {
        final at = Offset(x(i), y(valueOf(point)));
        final radius = i == selected ? 6.0 : 4.0;
        canvas.drawCircle(at, radius + 2, Paint()..color = AppColors.surface);
        canvas.drawCircle(at, radius, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.showEma != showEma;
}
