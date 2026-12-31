import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/every_second.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/queue_service.dart';

/// The patient's estimate in whole minutes, counting down from when the server
/// made it. Every new estimate starts it again. Reaching zero does not mean the
/// doctor is ready, so words replace it then.
class WaitCountdown extends StatelessWidget {
  const WaitCountdown({
    super.key,
    required this.entry,
    required this.isLive,
    this.hasRing = false,
    this.style,
    this.textAlign,
  });
  final QueueEntry entry;

  /// A saved estimate stands still, because it may no longer be true.
  final bool isLive;

  /// Draws the time inside a ring that empties as it passes.
  final bool hasRing;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final minutes = entry.etaEmaMinutes;
    if (minutes == null) return _text('Estimate unavailable');
    if (!isLive) return _time(context, minutes, 0);
    return EverySecond(
      builder: (context) {
        final left = _secondsLeft(minutes);
        if (left == 0) {
          return _text(
            entry.position == 1 ? "You're next" : 'Longer than expected',
          );
        }
        return _time(context, left / 60, left / 60 / minutes);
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

  /// [share] is how much of the wait is left, from 0 to 1.
  Widget _time(BuildContext context, double minutes, double share) {
    final time = wholeMinutes(minutes);
    // Enlarged text would not fit inside the ring.
    return hasRing && !hasLargeText(context)
        ? _Ring(time: time, share: share)
        : _text(time, spoken: 'Estimated wait about $time');
  }

  Widget _text(String text, {String? spoken}) =>
      Text(text, semanticsLabel: spoken, textAlign: textAlign, style: style);
}

class _Ring extends StatelessWidget {
  const _Ring({required this.time, required this.share});
  final String time;
  final double share;

  @override
  Widget build(BuildContext context) {
    final [number, unit] = time.split(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox.square(
        dimension: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: CircularProgressIndicator(
                value: share.clamp(0, 1).toDouble(),
                strokeWidth: 7,
                strokeCap: StrokeCap.round,
                color: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
              ),
            ),
            Center(
              child: Text.rich(
                TextSpan(
                  text: number,
                  children: [
                    TextSpan(
                      text: '\n$unit',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                semanticsLabel: 'about $time',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
