import 'package:flutter/material.dart';

/// A picture, a line and maybe a detail, in the middle of the page. Starts a
/// page about one thing, or says that a list is empty.
class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.picture,
    required this.title,
    this.detail,
  });
  final Widget picture;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      children: [
        ExcludeSemantics(child: picture),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (detail != null) ...[
          const SizedBox(height: 8),
          Text(detail!, textAlign: TextAlign.center),
        ],
      ],
    ),
  );
}
