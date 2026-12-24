import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'feedback_banner.dart';
import 'page_intro.dart';
import 'telequeue_card.dart';
import 'telequeue_scaffold.dart';

/// Profile tab. It never shows a name, email address or UID.
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    this.picture = const IconBadge(Icons.person, size: 120),
    required this.name,
    this.alias,
    required this.onSignOut,
  });
  final Widget picture;
  final String name;

  /// The patient's place label, such as P003, while in the queue.
  final String? alias;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageIntro(picture: picture, title: name, detail: alias),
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
