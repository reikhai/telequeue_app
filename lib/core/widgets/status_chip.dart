import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A state shown as text with an icon, never by colour alone.
class StatusChip extends StatelessWidget {
  const StatusChip._(
    this.label,
    this.icon,
    this.color,
    this.background, {
    this.hasMenu = false,
  });

  /// Whether the doctor is taking patients. [hasMenu] adds an arrow, for where
  /// it can be changed.
  const StatusChip.doctor({required bool isOnline, bool hasMenu = false})
    : this._(
        isOnline ? 'Online' : 'Offline',
        isOnline ? Icons.check_circle_outline : Icons.bedtime_outlined,
        isOnline ? AppColors.onSuccessSoft : AppColors.onNeutralSoft,
        isOnline ? AppColors.successSoft : AppColors.neutralSoft,
        hasMenu: hasMenu,
      );

  const StatusChip.inCall()
    : this._(
        'In call',
        Icons.videocam,
        AppColors.onSuccessSoft,
        AppColors.successSoft,
      );

  /// A waiting entry the doctor has approved.
  const StatusChip.priority()
    : this._(
        'Priority approved',
        Icons.arrow_upward,
        AppColors.onWarningSoft,
        AppColors.warningSoft,
      );

  /// [isLive] is false while the connection is down.
  const StatusChip.connection({required bool isLive})
    : this._(
        isLive ? 'Live' : 'Reconnecting',
        isLive ? Icons.wifi : Icons.wifi_off,
        isLive ? AppColors.onSuccessSoft : AppColors.onWarningSoft,
        isLive ? AppColors.successSoft : AppColors.warningSoft,
      );

  /// For a Priority Review status from the server.
  factory StatusChip.review(String? status) => switch (status) {
    'PENDING' => const StatusChip._(
      'Pending review',
      Icons.schedule,
      AppColors.onWarningSoft,
      AppColors.warningSoft,
    ),
    'APPROVED' => const StatusChip._(
      'Approved',
      Icons.check_circle_outline,
      AppColors.onSuccessSoft,
      AppColors.successSoft,
    ),
    'REJECTED' => const StatusChip._(
      'Rejected',
      Icons.cancel_outlined,
      AppColors.onDangerSoft,
      AppColors.dangerSoft,
    ),
    _ => const StatusChip._(
      'Unknown',
      Icons.help_outline,
      AppColors.textSecondary,
      AppColors.background,
    ),
  };

  final String label;
  final IconData icon;
  final Color color;
  final Color background;
  final bool hasMenu;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
        if (hasMenu) Icon(Icons.expand_more, size: 18, color: color),
      ],
    ),
  );
}
