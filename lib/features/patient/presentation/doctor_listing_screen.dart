import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../patient_feed.dart';

/// The one simulated doctor. The project has a single queue.
const doctorName = 'Dr. A';
const doctorSpecialty = 'General Practitioner';

/// Shown for a possible future version only. They have no data, no queue and
/// no action (specification v1.2, section 13).
const comingSoonDoctors = ['Dr. B', 'Dr. C'];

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
        Text('Choose a doctor', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        _DoctorCard(
          name: '$doctorName — Demo Doctor',
          onTap: onDoctor,
          details: [
            const Text(doctorSpecialty),
            const SizedBox(height: 6),
            Text('${waitingPreview(feed)} waiting · ${waitPreview(feed)}'),
          ],
        ),
        for (final name in comingSoonDoctors) _ComingSoonCard(name),
        const SizedBox(height: 4),
        const Text(
          'Only $doctorName is available in this research prototype.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// The number waiting, or a dash when there is none to show.
String waitingPreview(PatientFeed feed) =>
    '${feed.summary?.waitingCount ?? '—'}';

/// The estimate for a new arrival, or why there is none. An unconfirmed one is
/// never shown as current.
String waitPreview(PatientFeed feed) {
  final minutes = feed.summary?.estimatedWaitMinutes;
  return !feed.hasLiveSummary || minutes == null
      ? 'Estimate unavailable'
      : '≈ ${wholeMinutes(minutes)}';
}

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.name, required this.details, this.onTap});
  final String name;
  final List<Widget> details;

  /// Null for a doctor who cannot be chosen.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          DoctorAvatar(radius: 24, isEnabled: onTap != null),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: onTap == null ? AppColors.textSecondary : null,
                  ),
                ),
                const SizedBox(height: 2),
                ...details,
              ],
            ),
          ),
          if (onTap != null)
            const Icon(Icons.chevron_right, color: AppColors.primary),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: onTap == null ? AppColors.background : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cornerRadius),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}

/// A placeholder. Nothing on it can be tapped, also with a screen reader.
class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: _DoctorCard(
      name: name,
      details: const [
        Text(doctorSpecialty, style: TextStyle(color: AppColors.textSecondary)),
        SizedBox(height: 10),
        FilledButton(onPressed: null, child: Text('Coming Soon')),
      ],
    ),
  );
}

class DoctorAvatar extends StatelessWidget {
  const DoctorAvatar({super.key, required this.radius, this.isEnabled = true});
  final double radius;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: isEnabled ? AppColors.primarySoft : AppColors.border,
    child: Icon(
      Icons.medical_services_outlined,
      size: radius,
      color: isEnabled ? AppColors.primary : AppColors.textSecondary,
    ),
  );
}
