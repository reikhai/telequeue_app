import 'package:flutter/material.dart';

import '../../../core/widgets/feedback_banner.dart';
import '../../../core/widgets/home_hero.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../doctor_feed.dart';

class DoctorHome extends StatelessWidget {
  const DoctorHome({
    super.key,
    required this.feed,
    required this.onQueue,
    required this.onReviews,
    required this.onAnalytics,
  });
  final DoctorFeed feed;
  final VoidCallback onQueue;
  final VoidCallback onReviews;
  final VoidCallback onAnalytics;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Greeting(
        title: 'Hello, Test Doctor',
        subtitle: 'Your simulated clinic',
        trailing: feed.isReady && !feed.isLive
            ? const StatusChip.connection(isLive: false)
            : null,
      ),
      if (!feed.isReady)
        QueueLoading(failed: feed.failed)
      else ...[
        if (!feed.isLive) const OfflineNotice(),
        HomeHero(
          title: 'Queue Management',
          subtitle:
              '${feed.activeEntryId == null ? '' : 'In call · '}'
              '${feed.waiting.length} waiting',
          action: 'Open Queue',
          onTap: onQueue,
        ),
        const SectionTitle('Tools'),
        FeatureGrid(
          tiles: [
            FeatureTile(
              icon: Icons.verified_user_outlined,
              title: 'Priority Review',
              subtitle: '${feed.withReview('PENDING').length} to decide',
              onTap: onReviews,
            ),
            FeatureTile(
              icon: Icons.bar_chart,
              title: 'Analytics',
              onTap: onAnalytics,
            ),
          ],
        ),
      ],
    ],
  );
}
