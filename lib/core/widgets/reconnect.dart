import 'dart:async';

import 'package:flutter/material.dart';

/// Lets any page ask for a new connection at once, without waiting for the
/// automatic one.
class Reconnect extends InheritedWidget {
  const Reconnect({super.key, required this.reconnect, required super.child});
  final Future<void> Function() reconnect;

  @override
  bool updateShouldNotify(Reconnect oldWidget) => false;
}

/// Runs one try at a time. What was missing replaces this widget when it
/// arrives, so still being here after a while means that the try failed.
mixin Retrying<W extends StatefulWidget> on State<W> {
  static const _patience = Duration(seconds: 5);
  Timer? _wait;
  bool hasRetried = false;

  bool get isTrying => _wait != null;

  void retry([VoidCallback? alsoDo]) {
    if (isTrying) return;
    final again = context.getInheritedWidgetOfExactType<Reconnect>()?.reconnect;
    // Nothing to do on an error: the wait below ends the try.
    again?.call().catchError((Object _) {});
    setState(() {
      _wait = Timer(
        _patience,
        () => setState(() {
          _wait = null;
          hasRetried = true;
        }),
      );
    });
    alsoDo?.call();
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }
}
