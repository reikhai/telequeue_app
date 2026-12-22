import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../services/priority_service.dart';

/// Live status of one request, in plain language.
class PriorityStatusCard extends StatefulWidget {
  const PriorityStatusCard({
    super.key,
    required this.requestId,
    required this.priority,
    this.onTap,
  });
  final String requestId;
  final PriorityService priority;

  /// Opens the full progress. Without it, this is the full progress.
  final VoidCallback? onTap;

  @override
  State<PriorityStatusCard> createState() => _PriorityStatusCardState();
}

class _PriorityStatusCardState extends State<PriorityStatusCard> {
  late final _request = widget.priority.watchRequest(widget.requestId);

  @override
  Widget build(BuildContext context) => LiveBuilder<PriorityRequest?>(
    stream: _request,
    isEmpty: (request) => request == null,
    builder: (context, live) {
      final request = live.value;
      final isDecided = const {
        'APPROVED',
        'REJECTED',
      }.contains(request?.status);
      final status = request?.status;
      final (background, color) = switch (status) {
        'APPROVED' => (AppColors.successSoft, AppColors.onSuccessSoft),
        'REJECTED' => (AppColors.dangerSoft, AppColors.onDangerSoft),
        _ => (AppColors.warningSoft, AppColors.onWarningSoft),
      };
      final chip = StatusChip.review(status);
      final title = Row(
        children: [
          Icon(chip.icon, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              chip.label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (widget.onTap != null) Icon(Icons.chevron_right, color: color),
        ],
      );
      if (widget.onTap != null) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(cornerRadius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                alignment: Alignment.center,
                child: title,
              ),
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TeleQueueCard(
            color: background,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                const SizedBox(height: 8),
                Text(switch (status) {
                  'PENDING' =>
                    'Your place stays the same until the doctor decides.',
                  'APPROVED' =>
                    'You are now ahead of patients without approval.',
                  'REJECTED' => 'You keep your normal place in the queue.',
                  _ => 'Your position is not affected.',
                }),
              ],
            ),
          ),
          if (request != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _Step(
                    'Request Submitted',
                    time: request.requestedAt,
                    state: _StepState.done,
                  ),
                  _Step(
                    'Under Review',
                    state: isDecided ? _StepState.done : _StepState.current,
                  ),
                  _Step(
                    'Decision',
                    time: request.decidedAt,
                    state: isDecided ? _StepState.done : _StepState.next,
                    isLast: true,
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

enum _StepState { done, current, next }

class _Step extends StatelessWidget {
  const _Step(
    this.label, {
    this.time,
    required this.state,
    this.isLast = false,
  });
  final String label;
  final DateTime? time;
  final _StepState state;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final (icon, color, meaning) = switch (state) {
      _StepState.done => (Icons.check_circle, AppColors.success, 'Done'),
      _StepState.current => (Icons.pending, AppColors.warning, 'Now'),
      _StepState.next => (
        Icons.circle_outlined,
        AppColors.fieldBorder,
        'Not yet',
      ),
    };
    final note = switch (time) {
      final time? =>
        '${MaterialLocalizations.of(context).formatMediumDate(time)}, '
            '${TimeOfDay.fromDateTime(time).format(context)}',
      null => null,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Icon(icon, size: 28, color: color, semanticLabel: meaning),
              if (!isLast)
                Expanded(child: Container(width: 2, color: AppColors.border)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 2, bottom: isLast ? 0 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (note != null)
                    Text(note, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
