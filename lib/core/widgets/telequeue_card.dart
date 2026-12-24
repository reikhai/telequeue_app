import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Whether the phone's text is so large that things side by side need a line
/// each.
bool hasLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

/// Rounded white panel with an optional heading.
class TeleQueueCard extends StatelessWidget {
  const TeleQueueCard({
    super.key,
    this.heading,
    this.icon,
    this.color = AppColors.surface,
    this.onTap,
    required this.child,
  });
  final String? heading;
  final IconData? icon;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cornerRadius),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: _content(context),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) => Column(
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
  );
}

/// An icon in a soft circle.
class IconBadge extends StatelessWidget {
  const IconBadge(
    this.icon, {
    super.key,
    this.size = 48,
    this.color = AppColors.primary,
    this.background = AppColors.primarySoft,
  });
  final IconData icon;
  final double size;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: size / 2,
    backgroundColor: background,
    child: Icon(icon, size: size / 2, color: color),
  );
}

/// One shortcut on a home screen.
class FeatureTile extends StatelessWidget {
  const FeatureTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = AppColors.primary,
    this.background = AppColors.primarySoft,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Of the icon and the circle behind it.
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    elevation: 2,
    shadowColor: AppColors.primary.withValues(alpha: 0.3),
    surfaceTintColor: Colors.transparent,
    borderRadius: BorderRadius.circular(cornerRadius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon, color: color, background: background),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Shortcuts, two per row, or one when the text is enlarged. A last one on its
/// own fills its row.
class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key, required this.tiles});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final perRow = hasLargeText(context) ? 1 : 2;
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += perRow)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < min(i + perRow, tiles.length); j++) ...[
                    if (j > i) const SizedBox(width: 12),
                    Expanded(child: tiles[j]),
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
