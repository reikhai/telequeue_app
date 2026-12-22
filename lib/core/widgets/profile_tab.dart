import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'feedback_banner.dart';
import 'telequeue_scaffold.dart';

/// Profile tab. It never shows a name, email address or UID.
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.name,
    this.alias,
    required this.onSignOut,
  });
  final String name;

  /// The patient's place label, such as P003, while in the queue.
  final String? alias;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const SizedBox(height: 8),
      const CircleAvatar(
        radius: 36,
        backgroundColor: AppColors.primarySoft,
        child: Icon(Icons.person, size: 40, color: AppColors.primary),
      ),
      const SizedBox(height: 12),
      Text(
        name,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      if (alias != null) Text(alias!, textAlign: TextAlign.center),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        style: dangerOutlinedStyle,
        onPressed: onSignOut,
        icon: const Icon(Icons.logout),
        label: const Text('Sign Out'),
      ),
      const SimulationNotice(),
    ],
  );
}
