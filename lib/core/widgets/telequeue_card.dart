import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Rounded white panel with an optional heading.
class TeleQueueCard extends StatelessWidget {
  const TeleQueueCard({
    super.key,
    this.heading,
    this.icon,
    this.color = AppColors.surface,
    required this.child,
  });
  final String? heading;
  final IconData? icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(cornerRadius),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (heading != null) ...[
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  heading!,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        child,
      ],
    ),
  );
}

/// One shortcut on a home screen.
class FeatureTile extends StatelessWidget {
  const FeatureTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.isMain = false,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;

  /// The filled tile, for the main thing to do.
  final bool isMain;

  /// Null while the feature is not available; [subtitle] should say why.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    elevation: 2,
    shadowColor: AppColors.primary.withValues(alpha: 0.3),
    surfaceTintColor: Colors.transparent,
    borderRadius: BorderRadius.circular(cornerRadius),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: BoxDecoration(gradient: isMain ? brandGradient : null),
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 136),
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 34,
                color: isMain
                    ? Colors.white
                    : onTap == null
                    ? AppColors.textSecondary
                    : AppColors.primary,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isMain ? Colors.white : AppColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isMain ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// The main tile on its own row, then two per row, or one when the text is
/// enlarged.
class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key, required this.main, required this.tiles});
  final Widget main;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final perRow = MediaQuery.textScalerOf(context).scale(16) > 21 ? 1 : 2;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(width: double.infinity, child: main),
        ),
        for (var i = 0; i < tiles.length; i += perRow)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + perRow; j++) ...[
                    if (j > i) const SizedBox(width: 12),
                    Expanded(
                      child: j < tiles.length ? tiles[j] : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A name and its value on one row.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(cornerRadius),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Expanded(
          child: DefaultTextStyle.merge(
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
            child: value,
          ),
        ),
      ],
    ),
  );
}

/// Extra information, closed until tapped.
class DetailsTile extends StatelessWidget {
  const DetailsTile({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(title),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 12),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    shape: const Border(),
    children: [child],
  );
}
