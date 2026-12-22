import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/queue_service.dart';

/// The signed-in patient's own queue entry and the queue's totals, shared by
/// every patient screen.
class PatientFeed extends ChangeNotifier {
  PatientFeed(this._queue, String uid) {
    _markerChanges = _queue.myMarker(uid).listen(_onMarker, onError: _onError);
    _summaryChanges = _queue.queueSummary().listen((summary) {
      _summary = summary;
      notifyListeners();
    }, onError: _onError);
  }
  final QueueService _queue;
  late final StreamSubscription<Live<String?>> _markerChanges;
  late final StreamSubscription<Live<QueueSummary?>> _summaryChanges;
  StreamSubscription<Live<QueueEntry?>>? _entryChanges;
  Live<String?>? _marker;
  Live<QueueEntry?>? _entry;
  Live<QueueSummary?>? _summary;

  bool failed = false;

  /// ID of the waiting or active entry, or null when not in the queue.
  String? get entryId => _marker?.value;
  QueueEntry? get entry => _entry?.value;

  /// The queue's totals. Null until the server has sent some.
  QueueSummary? get summary => _summary?.value;

  /// Whether the server has confirmed [summary].
  bool get hasLiveSummary => _summary?.isLive ?? false;

  /// Whether there is anything to show yet. "Not in the queue" is only
  /// believed when the server says so, never from a saved copy.
  bool get isReady =>
      !failed &&
      switch (_marker) {
        null => false,
        Live(value: null, :final isLive) => isLive,
        _ => _entry != null && (_entry!.isLive || _entry!.value != null),
      };

  /// Whether the server has confirmed what is shown.
  bool get isLive =>
      isReady && (entryId == null ? _marker!.isLive : _entry!.isLive);

  bool get isWaiting => isReady && entry?.state == 'WAITING';
  bool get isInCall => isReady && entry?.state == 'IN_CALL';

  void _onMarker(Live<String?> marker) {
    if (marker.value != entryId) {
      _entryChanges?.cancel();
      _entry = null;
      _entryChanges = marker.value == null
          ? null
          : _queue.myEntry(marker.value!).listen((entry) {
              _entry = entry;
              notifyListeners();
            }, onError: _onError);
    }
    _marker = marker;
    notifyListeners();
  }

  void _onError(Object _) {
    failed = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _markerChanges.cancel();
    _summaryChanges.cancel();
    _entryChanges?.cancel();
    super.dispose();
  }
}
