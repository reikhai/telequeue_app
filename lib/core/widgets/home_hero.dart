import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'doctor_illustration.dart';
import 'telequeue_card.dart';

/// The big card at the top of a home screen, for the main thing to do. All of
/// it can be tapped.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Large text needs the whole width.
    final hasPicture = !hasLargeText(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        elevation: 4,
        shadowColor: AppColors.primary.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(cornerRadius),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: brandGradient),
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                if (hasPicture)
                  const Positioned(
                    right: 4,
                    bottom: 0,
                    child: DoctorIllustration(width: 156),
                  ),
                Container(
                  constraints: const BoxConstraints(minHeight: 180),
                  alignment: Alignment.centerLeft,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    hasPicture ? 160 : 20,
                    20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 22,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 16),
                      // Part of the card, not a second button.
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(cornerRadius),
                        ),
                        child: Text(
                          action,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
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
