import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';

/// Information only. It reads nothing, sends nothing and never affects the
/// queue.
class EmergencyHelpScreen extends StatelessWidget {
  const EmergencyHelpScreen({super.key, required this.onQueue});
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Emergency Help',
    children: [
      const PageIntro(
        picture: IconBadge(
          Icons.emergency_outlined,
          size: 120,
          color: AppColors.danger,
          background: AppColors.dangerSoft,
        ),
        title: 'TeleQueue cannot help in an emergency.',
        detail:
            'Contact your local emergency services now, or go to the nearest '
            'emergency department. Do not wait in this queue.\n\n'
            'This app will not contact anyone for you.',
      ),
      OutlinedButton(
        onPressed: () {
          onQueue();
          Navigator.pop(context);
        },
        child: const Text('Back to Queue'),
      ),
    ],
  );
}
