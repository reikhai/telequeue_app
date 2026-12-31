import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/queue_service.dart';

/// The signed-in patient's own queue entry and the queue's totals, shared by
/// every patient screen.
class PatientFeed extends ChangeNotifier {
  PatientFeed(this._queue, this._uid) {
    _listen();
  }

  void _listen() {
    _markerChanges = _queue.myMarker(_uid).listen(_onMarker, onError: _onError);
    _summaryChanges = _queue.queueSummary().listen((summary) {
      _summary = summary;
      notifyListeners();
    }, onError: _onError);
    // Without these reports the status still works, so an error is not shown.
    _seenChanges = _queue.doctorLastSeen().listen((seen) {
      final isFirst = _lastSeen == null;
      if (!seen.isLive || seen.value == null || seen.value == _lastSeen) return;
      _lastSeen = seen.value;
      _expectReport();
      if (isFirst) _checkDoctor(); // it may be an old report
    }, onError: (Object _) {});
  }

  /// Reads everything again. An error ended the reading.
  void retry() {
    _stopListening();
    _marker = null;
    _entry = null;
    failed = false;
    _listen();
    notifyListeners();
  }

  void _stopListening() {
    _markerChanges.cancel();
    _summaryChanges.cancel();
    _seenChanges.cancel();
    _entryChanges?.cancel();
  }

  /// Longer than the server's limit, so its answer is ready by then.
  static const _reportLimit = Duration(seconds: 47);
  static const _checkAgain = Duration(seconds: 15);
  DateTime? _lastSeen;
  Timer? _overdue;

  /// Counts from when a report arrives, so this phone's clock can be wrong.
  void _expectReport() {
    _overdue?.cancel();
    _overdue = Timer(_reportLimit, () {
      _checkDoctor();
      _overdue = Timer.periodic(_checkAgain, (_) => _checkDoctor());
    });
  }

  Future<void> _checkDoctor() async {
    if (!isDoctorOnline) return;
    try {
      await _queue.checkDoctorPresence();
    } catch (_) {
      // Tried again soon.
    }
  }

  final QueueService _queue;
  final String _uid;
  late StreamSubscription<Live<String?>> _markerChanges;
  late StreamSubscription<Live<QueueSummary?>> _summaryChanges;
  late StreamSubscription<Live<DateTime?>> _seenChanges;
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

  bool get isDoctorOnline => summary?.isOnline ?? true;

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
    _stopListening();
    _overdue?.cancel();
    super.dispose();
  }
}
