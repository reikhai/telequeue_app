import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/bottom_sheets.dart';
import '../../../core/widgets/page_intro.dart';
import '../../../core/widgets/queue_actions.dart';
import '../../../core/widgets/sample_label.dart';
import '../../../core/widgets/telequeue_card.dart';
import '../../../core/widgets/telequeue_scaffold.dart';
import '../../../services/queue_service.dart';
import '../../../services/sample_mc_service.dart';

/// Issues the sample certificate of a completed consultation, or shows that it
/// has been issued. Only made-up text belongs here.
class SampleMcFormScreen extends StatefulWidget {
  const SampleMcFormScreen({
    super.key,
    required this.entry,
    required this.sampleMc,
  });
  final QueueEntry entry;
  final SampleMcService sampleMc;

  @override
  State<SampleMcFormScreen> createState() => _SampleMcFormScreenState();
}

class _SampleMcFormScreenState extends State<SampleMcFormScreen>
    with QueueActions {
  late final _certificate = widget.sampleMc.certificateOf(widget.entry.id);
  static const _startLabel = 'Sample leave start';
  static const _endLabel = 'Sample leave end';
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  DateTime _start = DateUtils.dateOnly(DateTime.now());
  late DateTime _end = _start;

  /// The server created it; its record is on the way.
  bool _issued = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  // The server checks all of this again.
  static String? _checkReason(String? value) {
    final reason = value?.trim() ?? '';
    if (reason.isEmpty) return 'Enter a demo reason.';
    if (reason.length < 5) return 'Use at least 5 characters.';
    if (!RegExp(r'^[\x20-\x7E\s]+$').hasMatch(reason)) {
      return 'Use English letters, numbers and punctuation only.';
    }
    return null;
  }

  Future<void> _issue() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final done = await run(
      () => widget.sampleMc.issue(
        widget.entry.id,
        reason: _reason.text.trim(),
        leaveStart: _start,
        leaveEnd: _end,
      ),
    );
    if (done && mounted) setState(() => _issued = true);
  }

  Future<void> _pickStart() async {
    final day = await _pick(
      _startLabel,
      _start,
      from: DateTime(_start.year - 1),
    );
    if (day == null) return;
    setState(() {
      _start = day;
      if (_end.isBefore(day)) _end = day;
    });
  }

  Future<void> _pickEnd() async {
    final day = await _pick(_endLabel, _end, from: _start);
    if (day != null) setState(() => _end = day);
  }

  Future<DateTime?> _pick(
    String title,
    DateTime day, {
    required DateTime from,
  }) {
    FocusScope.of(context).unfocus();
    return pickDay(
      context,
      title: title,
      day: day,
      first: from,
      last: DateTime(day.year + 1, 12, 31),
    );
  }

  Widget _dateField(String label, DateTime day, VoidCallback onTap) =>
      PickerField(
        label: label,
        value: MaterialLocalizations.of(context).formatCompactDate(day),
        icon: Icons.calendar_today_outlined,
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) => TeleQueueScaffold(
    title: 'Issue Sample MC',
    children: [
      const SampleLabel(),
      LiveBuilder<SampleMc?>(
        what: 'certificate',
        stream: _certificate,
        isEmpty: (certificate) => certificate == null,
        builder: (context, live) => switch (live.value) {
          final certificate? => _Issued(certificate, widget.entry),
          null => _buildForm(),
        },
      ),
      ...errorNotice,
    ],
  );

  Widget _buildForm() {
    final isBusy = busy || _issued;
    final start = _dateField(_startLabel, _start, _pickStart);
    final end = _dateField(_endLabel, _end, _pickEnd);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.entry.label} · Dr. A',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            'Consultation ${widget.entry.id}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _reason,
            enabled: !isBusy,
            minLines: 3,
            maxLines: 5,
            maxLength: 200,
            validator: _checkReason,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              labelText: 'Reason (Demo Only)',
              alignLabelWithHint: true,
              hintText: 'e.g. Sample leave request for UI testing',
              helperText:
                  'Use fictional text only. No real symptoms or medical '
                  'details.',
              helperMaxLines: 4,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          if (hasLargeText(context)) ...[
            start,
            const SizedBox(height: 12),
            end,
          ] else
            Row(
              children: [
                Expanded(child: start),
                const SizedBox(width: 12),
                Expanded(child: end),
              ],
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: isBusy ? null : _issue,
            child: BusyLabel(
              'Generate Sample MC PDF',
              busy: isBusy,
              busyLabel: 'Generating...',
            ),
          ),
        ],
      ),
    );
  }
}

class _Issued extends StatelessWidget {
  const _Issued(this.certificate, this.entry);
  final SampleMc certificate;
  final QueueEntry entry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageIntro(
        picture: const IconBadge(
          Icons.check,
          size: 120,
          color: AppColors.success,
          background: AppColors.successSoft,
        ),
        title: 'Sample MC created',
        detail:
            '${certificate.certificateId} is ready for ${entry.label} to '
            'view and download.',
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
