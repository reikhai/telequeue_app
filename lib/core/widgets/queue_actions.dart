import 'package:flutter/material.dart';

import '../../services/queue_service.dart';
import 'feedback_banner.dart';
import 'spinner.dart';

/// Rounds an estimate up to whole minutes, ignoring tiny calculation noise.
String wholeMinutes(double? minutes) =>
    minutes == null ? 'unavailable' : '${(minutes - 1e-6).ceil()} min';

/// Runs one queue action at a time and holds its error message. Nothing on
/// screen changes until the server confirms it.
mixin QueueActions<W extends StatefulWidget> on State<W> {
  bool busy = false;
  String? _error;

  /// Returns whether the action succeeded.
  Future<bool> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      _error = null;
    });
    String? error;
    try {
      await action();
    } on QueueException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Something went wrong. Please try again.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        _error = error;
      });
    }
    return error == null;
  }

  List<Widget> get errorNotice => [
    if (_error != null) ...[
      const SizedBox(height: 12),
      FeedbackBanner(_error!, kind: FeedbackKind.error),
    ],
  ];
}

/// A button's text, replaced by progress while [busy].
class BusyLabel extends StatelessWidget {
  const BusyLabel(
    this.label, {
    super.key,
    required this.busy,
    this.busyLabel = 'Please wait...',
  });
  final String label;
  final bool busy;
  final String busyLabel;

  @override
  Widget build(BuildContext context) => busy
      ? Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Spinner(radius: 9, color: DefaultTextStyle.of(context).style.color),
            const SizedBox(width: 10),
            Flexible(child: Text(busyLabel)),
          ],
        )
      : Text(label);
}

/// Builds from a live value. Shows a loading message until there is one, and
/// never presents unconfirmed data as current.
class LiveBuilder<T> extends StatefulWidget {
  const LiveBuilder({
    super.key,
    required this.open,
    this.what = 'queue',
    required this.isEmpty,
    required this.builder,
  });

  /// Starts reading. Called once, and again for each retry.
  final Stream<Live<T>> Function() open;

  /// Named while it loads.
  final String what;

  /// Whether a value means "nothing there". That is only believed when live:
  /// an empty saved copy does not mean there is nothing on the server.
  final bool Function(T) isEmpty;
  final Widget Function(BuildContext, Live<T>) builder;

  @override
  State<LiveBuilder<T>> createState() => _LiveBuilderState<T>();
}

class _LiveBuilderState<T> extends State<LiveBuilder<T>> {
  late Stream<Live<T>> _stream = widget.open();

  @override
  Widget build(BuildContext context) => StreamBuilder<Live<T>>(
    stream: _stream,
    builder: (context, snapshot) {
      final live = snapshot.data;
      if (snapshot.hasError ||
          live == null ||
          (!live.isLive && widget.isEmpty(live.value))) {
        return QueueLoading(
          what: widget.what,
          failed: snapshot.hasError,
          onRetry: () => setState(() => _stream = widget.open()),
        );
      }
      return widget.builder(context, live);
    },
  );
}
