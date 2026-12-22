import 'package:flutter/material.dart';

import '../../../core/widgets/feedback_banner.dart';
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
      const FeedbackBanner(
        'TeleQueue cannot help in an emergency.',
        kind: FeedbackKind.error,
      ),
      const TeleQueueCard(
        child: Text(
          'Contact your local emergency services now, or go to the nearest '
          'emergency department. Do not wait in this queue.\n\n'
          'This app will not contact anyone for you.',
        ),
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
