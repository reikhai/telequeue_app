import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Scrolling page content, kept to a readable width.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.footer});
  final List<Widget> children;

  /// Stays in view below the scrolling content.
  final Widget? footer;

  Widget _narrow(Widget child) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: _narrow(
              // Scrolling then moves the page instead of drawing it again.
              RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: _narrow(SizedBox(width: double.infinity, child: footer)),
          ),
      ],
    ),
  );
}

/// A page opened from another one. It shows Back.
class TeleQueueScaffold extends StatelessWidget {
  const TeleQueueScaffold({
    super.key,
    required this.title,
    this.footer,
    required this.children,
  });
  final String title;
  final Widget? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageBody(footer: footer, children: children),
  );
}

class ShellTab {
  const ShellTab({
    required this.label,
    this.title,
    required this.icon,
    required this.selectedIcon,
    required this.body,
  });
  final String label;

  /// Null on a home tab, which starts with a greeting instead.
  final String? title;
  final IconData icon;
  final IconData selectedIcon;
  final Widget body;
}

/// A role's home: tabs along the bottom, each keeping its own state. A tab is
/// built when first opened, and its animations and clocks rest while hidden.
class TeleQueueShell extends StatefulWidget {
  const TeleQueueShell({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.trailing,
    this.banner,
  });
  final List<ShellTab> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  /// Shown at the right of the header.
  final Widget? trailing;

  /// Stays at the very top of every tab.
  final Widget? banner;

  @override
  State<TeleQueueShell> createState() => _TeleQueueShellState();
}

class _TeleQueueShellState extends State<TeleQueueShell> {
  final _opened = <int>{};

  @override
  Widget build(BuildContext context) {
    final TeleQueueShell(:banner, :selected) = widget;
    _opened.add(selected);
    final page = _page();
    // Always the same tree, so the tabs keep their state as this comes and goes.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Home has no app bar to turn the time dark again after a purple page.
      value: SystemUiOverlayStyle.dark,
      child: Column(
        children: [
          banner ?? const SizedBox.shrink(),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: banner != null,
              child: page,
            ),
          ),
        ],
      ),
    );
  }

  Widget _page() {
    final TeleQueueShell(:tabs, :selected, :trailing) = widget;
    return Scaffold(
      appBar: tabs[selected].title == null
          ? null
          : AppBar(
              title: Text(tabs[selected].title!),
              actions: [
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: trailing,
                  ),
              ],
            ),
      body: IndexedStack(
        index: selected,
        children: [
          for (final (i, tab) in tabs.indexed)
            TickerMode(
              enabled: i == selected,
              child: _opened.contains(i) ? tab.body : const SizedBox.shrink(),
            ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: widget.onSelected,
          destinations: [
            for (final tab in tabs)
              NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.selectedIcon, color: AppColors.primary),
                label: tab.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// The top of a home tab.
class Greeting extends StatelessWidget {
  const Greeting({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    ),
  );
}

/// The heading of one part of a page.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// Joined buttons that switch between views.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(cornerRadius),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                child: Material(
                  type: MaterialType.transparency,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: value == selected ? brandGradient : null,
                      borderRadius: BorderRadius.circular(cornerRadius),
                    ),
                    child: InkWell(
                      onTap: () => onSelected(value),
                      borderRadius: BorderRadius.circular(cornerRadius),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.all(6),
                        alignment: Alignment.center,
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: value == selected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
