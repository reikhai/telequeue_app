import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/home_hero.dart';
import '../../../core/widgets/pulse_dot.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../patient_feed.dart';
import 'doctor_listing_screen.dart';
import 'queue_line.dart';
import 'wait_countdown.dart';

class PatientHome extends StatelessWidget {
  const PatientHome({
    super.key,
    required this.feed,
    required this.onDoctors,
    required this.onQueue,
    required this.onCertificates,
    required this.onHelp,
  });
  final PatientFeed feed;
  final VoidCallback onDoctors;
  final VoidCallback onQueue;
  final VoidCallback onCertificates;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final entry = feed.entry;
    return PageBody(
      children: [
        Greeting(
          title: 'Hello, Patient',
          subtitle: 'How can we help you today?',
          trailing: feed.isReady && !feed.isLive
              ? const StatusChip.connection(isLive: false)
              : null,
        ),
        HomeHero(
          title: doctorSpecialty,
          subtitle: 'Simulated video consultation',
          action: 'See Doctors',
          onTap: onDoctors,
        ),
        if (!feed.isReady)
          QueueLoading(
            failed: feed.failed,
            note: ' If you are in the queue, you keep your place.',
            onRetry: feed.retry,
          )
        else if (feed.isWaiting)
          _QueueStatus(
            entry: entry!,
            isLive: feed.isLive,
            isPaused: !feed.isDoctorOnline,
            onTap: onQueue,
          ),
        const SectionTitle('Services'),
        FeatureGrid(
          tiles: [
            FeatureTile(
              icon: Icons.groups_outlined,
              title: 'My Queue',
              onTap: onQueue,
            ),
            FeatureTile(
              icon: Icons.emergency_outlined,
              title: 'Emergency Help',
              color: AppColors.danger,
              background: AppColors.dangerSoft,
              onTap: onHelp,
            ),
            FeatureTile(
              icon: Icons.description_outlined,
              title: 'My Sample Certificates',
              onTap: onCertificates,
            ),
          ],
        ),
        if (feed.isReady && feed.entryId == null) ...const [
          SectionTitle('How it works'),
          TeleQueueCard(
            child: Column(
              children: [
                _Step(Icons.person_search_outlined, 'Choose a doctor'),
                _Step(Icons.schedule, 'Wait for your turn'),
                _Step(Icons.videocam_outlined, 'Join the video call'),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The patient's place in the queue, opening My Queue.
class _QueueStatus extends StatelessWidget {
  const _QueueStatus({
    required this.entry,
    required this.isLive,
    required this.isPaused,
    required this.onTap,
  });
  final QueueEntry entry;
  final bool isLive;
  final bool isPaused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Material(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(cornerRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const IconBadge(Icons.schedule, background: AppColors.surface),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Position ${entry.position}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 6),
                        PulseDot(isLive: isLive),
                      ],
                    ),
                    Text(patientsAhead(entry.position!)),
                    if (isPaused)
                      const Text('The doctor is offline')
                    else if (isLive)
                      WaitCountdown(
                        entry: entry,
                        isLive: true,
                        prefix: 'Estimated wait ',
                      )
                    else
                      const Text('May be out of date'),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.primary),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        IconBadge(icon, size: 40),
        const SizedBox(width: 14),
        Expanded(child: Text(label)),
      ],
    ),
  );
}
