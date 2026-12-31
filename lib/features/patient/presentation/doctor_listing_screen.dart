import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../patient_feed.dart';
import 'waiting_stats.dart';
import '../../../core/widgets/telequeue_card.dart';

/// The one simulated doctor. The project has a single queue.
const doctorName = 'Dr. A';
const doctorSpecialty = 'General Practitioner';
const doctorOfflineMessage =
    'Not taking new patients now. Please check again later.';

/// Shown for a possible future version only. They have no data, no queue and
/// no action (specification v1.2, section 13).
const comingSoonDoctors = {'Dr. B': DoctorLook.b, 'Dr. C': DoctorLook.c};

class DoctorListingScreen extends StatelessWidget {
  const DoctorListingScreen({
    super.key,
    required this.feed,
    required this.onDoctor,
  });
  final PatientFeed feed;
  final VoidCallback onDoctor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) => TeleQueueScaffold(
      title: doctorSpecialty,
      children: [
        if (!feed.hasLiveSummary) const OfflineNotice(),
        const SectionTitle('Choose a doctor'),
        _DoctorCard(feed: feed, onTap: onDoctor),
        const SizedBox(height: 8),
        for (final MapEntry(key: name, value: look)
            in comingSoonDoctors.entries)
          _ComingSoonCard(name, look),
      ],
    ),
  );
}

/// The doctor who can be chosen. All of the card can be tapped.
class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.feed, required this.onTap});
  final PatientFeed feed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppColors.surface,
      elevation: 3,
      shadowColor: AppColors.primary.withValues(alpha: 0.3),
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(cornerRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _NameRow(
                avatar: DoctorAvatar(
                  radius: 32,
                  isEnabled: feed.isDoctorOnline,
                ),
                name: '$doctorName — Demo Doctor',
                trailing: feed.isDoctorOnline
                    ? const Icon(Icons.chevron_right, color: AppColors.primary)
                    : const StatusChip.doctor(isOnline: false),
              ),
              const Divider(height: 32, color: AppColors.border),
              if (feed.isDoctorOnline)
                WaitingStats(feed: feed)
              else
                const Text(
                  doctorOfflineMessage,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A placeholder. Nothing on it can be tapped, also with a screen reader.
class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard(this.name, this.look);
  final String name;
  final DoctorLook look;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: _NameRow(
        avatar: DoctorAvatar(radius: 24, look: look, isEnabled: false),
        name: name,
        color: AppColors.textSecondary,
        trailing: const TextButton(onPressed: null, child: Text('Coming Soon')),
      ),
    ),
  );
}

class _NameRow extends StatelessWidget {
  const _NameRow({
    required this.avatar,
    required this.name,
    this.color,
    required this.trailing,
  });
  final Widget avatar;
  final String name;
  final Color? color;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    // Large text needs the end of the row too.
    final isLarge = hasLargeText(context);
    return Row(
      children: [
        avatar,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              if (isLarge) trailing,
            ],
          ),
        ),
        if (!isLarge) trailing,
      ],
    );
  }
}
