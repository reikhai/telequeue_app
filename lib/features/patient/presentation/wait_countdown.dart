import 'package:flutter/material.dart';

import '../../../core/widgets/every_second.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../services/queue_service.dart';

/// The patient's estimate, counting down from when the server made it. Every
/// new estimate starts it again. Reaching zero does not mean the doctor is
/// ready, so words replace it then.
class WaitCountdown extends StatelessWidget {
  const WaitCountdown({
    super.key,
    required this.entry,
    required this.isLive,
    this.prefix = '',
    this.style,
    this.textAlign,
  });
  final QueueEntry entry;

  /// A saved estimate stands still, because it may no longer be true.
  final bool isLive;

  /// Goes before the time, but not before words.
  final String prefix;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final minutes = entry.etaEmaMinutes;
    if (minutes == null) return _text('Estimate unavailable');
    if (!isLive) return _text('$prefix≈ ${wholeMinutes(minutes)}');
    return EverySecond(
      builder: (context) {
        final left = _secondsLeft(minutes);
        if (left == 0) {
          return _text(
            entry.position == 1 ? "You're next" : 'Longer than expected',
          );
        }
        return _text(
          '$prefix≈ ${_clock(left)}',
          // A screen reader hears minutes, not a change every second.
          spoken: '${prefix}about ${wholeMinutes(left / 60)}',
        );
      },
    );
  }

  int _secondsLeft(double minutes) {
    final total = (minutes * 60 - 1e-4).ceil();
    final madeAt = entry.etaCalculatedAt;
    final passed = madeAt == null
        ? 0
        : DateTime.now().difference(madeAt).inSeconds;
    // The phone's clock can be slightly behind the server's.
    return (total - passed).clamp(0, total < 0 ? 0 : total);
  }

  static String _clock(int seconds) {
    String two(int n) => '$n'.padLeft(2, '0');
    final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
    return hours > 0
        ? '$hours:${two(minutes)}:${two(seconds % 60)}'
        : '$minutes:${two(seconds % 60)}';
  }

  Widget _text(String text, {String? spoken}) => Text(
    text,
    semanticsLabel: spoken,
    textAlign: textAlign,
    // Digits of one width, so the time does not shake.
    style: (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}
