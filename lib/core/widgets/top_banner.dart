import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'telequeue_card.dart';

/// Shows one message at a time at the top of the screen, over any page, as an
/// iPhone notification does. It leaves by itself, so never put anything here
/// that cannot be read elsewhere.
class TopBanner {
  OverlayEntry? _entry;

  void show(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    required VoidCallback onTap,
  }) {
    hide();
    HapticFeedback.mediumImpact();
    final entry = OverlayEntry(
      builder: (_) => _Banner(
        icon: icon,
        color: color,
        title: title,
        message: message,
        onTap: () {
          hide();
          onTap();
        },
        onDone: hide,
      ),
    );
    _entry = entry;
    Navigator.of(context, rootNavigator: true).overlay!.insert(entry);
  }

  void hide() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}

class _Banner extends StatefulWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.onTap,
    required this.onDone,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final VoidCallback onTap;
  final VoidCallback onDone;

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..forward();
  late final _limit = Timer(const Duration(seconds: 6), _leave);

  @override
  void initState() {
    super.initState();
    _limit; // starts now
  }

  @override
  void dispose() {
    _limit.cancel();
    _slide.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    await _slide.reverse();
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    top: 0,
    left: 0,
    right: 0,
    child: SlideTransition(
      position: _slide.drive(
        Tween(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOut)),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: Dismissible(
                key: const ValueKey('banner'),
                direction: DismissDirection.up,
                onDismissed: (_) => widget.onDone(),
                child: Semantics(
                  liveRegion: true, // read aloud when it appears
                  button: true,
                  child: Material(
                    color: AppColors.surface,
                    elevation: 8,
                    shadowColor: AppColors.textPrimary.withValues(alpha: 0.4),
                    surfaceTintColor: Colors.transparent,
                    borderRadius: BorderRadius.circular(cornerRadius),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: widget.onTap,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            IconBadge(
                              widget.icon,
                              size: 40,
                              color: widget.color,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    widget.message,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
