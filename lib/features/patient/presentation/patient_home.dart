import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../patient_feed.dart';
import 'doctor_listing_screen.dart';

class PatientHome extends StatelessWidget {
  const PatientHome({
    super.key,
    required this.feed,
    required this.onDoctors,
    required this.onQueue,
    required this.onHelp,
  });
  final PatientFeed feed;
  final VoidCallback onDoctors;
  final VoidCallback onQueue;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final entry = feed.entry;
    return PageBody(
      children: [
        Greeting(
          title: 'Hello, Patient',
          trailing: feed.isReady && !feed.isLive
              ? const StatusChip.connection(isLive: false)
              : null,
        ),
        if (!feed.isReady)
          QueueLoading(failed: feed.failed)
        else if (entry?.state == 'WAITING')
          _Summary(
            'Position ${entry!.position}',
            feed.isLive
                ? 'Estimated wait ≈ ${wholeMinutes(entry.etaEmaMinutes)}'
                : 'May be out of date',
          )
        else if (entry?.state == 'IN_CALL')
          const _Summary('Doctor called you', 'Open your queue to join'),
        FeatureGrid(
          main: FeatureTile(
            icon: Icons.medical_services_outlined,
            title: doctorSpecialty,
            subtitle: 'Simulated consultation',
            isMain: true,
            onTap: onDoctors,
          ),
          tiles: [
            FeatureTile(
              icon: Icons.groups_outlined,
              title: 'My Queue',
              onTap: onQueue,
            ),
            FeatureTile(
              icon: Icons.emergency_outlined,
              title: 'Emergency Help',
              onTap: onHelp,
            ),
          ],
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.title, this.detail);
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => TeleQueueCard(
    color: AppColors.primarySoft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(detail),
      ],
    ),
  );
}
