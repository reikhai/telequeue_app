import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Slides an iPhone action sheet up from the bottom. The app has no pop-ups in
/// the middle of the screen. Tapping outside closes it, as [cancelLabel] does.
Future<T?> _showSheet<T>(
  BuildContext context, {
  required String title,
  required Widget? message,
  required String cancelLabel,
  List<Widget> Function(BuildContext)? actions,
}) => showCupertinoModalPopup<T>(
  context: context,
  builder: (context) => CupertinoActionSheet(
    title: Text(title, style: const TextStyle(color: AppColors.textSecondary)),
    message: message == null
        ? null
        : DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.textSecondary),
            child: message,
          ),
    actions: actions?.call(context),
    cancelButton: CupertinoActionSheetAction(
      isDefaultAction: true,
      onPressed: () => Navigator.pop(context),
      child: _Label(cancelLabel),
    ),
  ),
);

/// A button's words: purple, or the iPhone's red for giving something up. It
/// is the iPhone's darker red, because the usual one is too pale on the sheet.
class _Label extends StatelessWidget {
  const _Label(this.text, {this.isDanger = false});
  final String text;
  final bool isDanger;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: 18,
      color: isDanger
          ? CupertinoColors.systemRed.highContrastColor
          : AppColors.primary,
    ),
  );
}

/// Asks before an action that cannot be undone. Closing the sheet means no.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool isDanger = false,
}) async =>
    await _showSheet<bool>(
      context,
      title: title,
      message: Text(message),
      cancelLabel: cancelLabel,
      actions: (context) => [
        CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context, true),
          child: _Label(confirmLabel, isDanger: isDanger),
        ),
      ],
    ) ??
    false;

/// Explains something.
Future<void> showInfo(
  BuildContext context, {
  required String title,
  required String message,
}) => _showSheet<void>(
  context,
  title: title,
  message: Text(message),
  cancelLabel: 'Close',
);

/// Picks a day on the iPhone's wheels. Null when closed without Done.
Future<DateTime?> pickDay(
  BuildContext context, {
  required String title,
  required DateTime day,
  required DateTime first,
  required DateTime last,
}) {
  var picked = day;
  return _showSheet<DateTime>(
    context,
    title: title,
    message: SizedBox(
      height: 200,
      child: CupertinoDatePicker(
        mode: CupertinoDatePickerMode.date,
        initialDateTime: day,
        minimumDate: first,
        maximumDate: last,
        onDateTimeChanged: (value) => picked = value,
      ),
    ),
    cancelLabel: 'Cancel',
    actions: (context) => [
      CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(context, DateUtils.dateOnly(picked)),
        child: const _Label('Done'),
      ),
    ],
  );
}

/// Picks one of [options], returning its place in the list.
Future<int?> pickOption(
  BuildContext context, {
  required String title,
  required List<String> options,
  required int selected,
}) => _showSheet<int>(
  context,
  title: title,
  message: null,
  cancelLabel: 'Cancel',
  actions: (context) => [
    for (final (i, option) in options.indexed)
      Semantics(
        selected: i == selected,
        child: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context, i),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Label(option)),
              if (i == selected) ...const [
                SizedBox(width: 8),
                Icon(
                  CupertinoIcons.checkmark_alt,
                  size: 20,
                  color: AppColors.primary,
                ),
              ],
            ],
          ),
        ),
      ),
  ],
);

/// Looks like a text field, and opens a sheet to choose its value.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    this.icon = Icons.expand_more,
    required this.onTap,
  });
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(cornerRadius),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: Icon(icon, size: 20),
        ),
        child: Text(value),
      ),
    ),
  );
}
