import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/priority_service.dart';
import '../../services/queue_service.dart';

/// The doctor's live view of the queue, shared by every doctor tab.
class DoctorFeed extends ChangeNotifier {
  DoctorFeed(this._queue, this._priority) {
    _changes = _listen();
  }
  final QueueService _queue;
  final PriorityService _priority;
  late List<StreamSubscription<void>> _changes;

  List<StreamSubscription<void>> _listen() => [
    _follow(_queue.doctorState(), (value) => _state = value),
    _follow(_queue.doctorWaitingList(), (value) => _waiting = value),
    _follow(_priority.recentRequests(), (value) => _requests = value),
  ];

  /// Reads everything again. An error ended the reading.
  void retry() {
    _stopListening();
    _state = null;
    _waiting = null;
    _requests = null;
    failed = false;
    _changes = _listen();
    notifyListeners();
  }

  void _stopListening() {
    for (final change in _changes) {
      change.cancel();
    }
  }

  Live<DoctorState>? _state;
  Live<List<QueueEntry>>? _waiting;
  Live<Map<String, PriorityRequest>>? _requests;

  bool failed = false;

  StreamSubscription<void> _follow<T>(
    Stream<Live<T>> stream,
    void Function(Live<T>) save,
  ) => stream.listen(
    (value) {
      save(value);
      notifyListeners();
    },
    onError: (Object _) {
      failed = true;
      notifyListeners();
    },
  );

  /// Whether there is anything to show yet. An empty saved copy does not mean
  /// the queue is empty, so that waits for the server.
  bool get isReady {
    bool usable<T>(Live<T>? live, bool Function(T) isEmpty) =>
        live != null && (live.isLive || !isEmpty(live.value));
    return !failed &&
        usable(_state, (state) => state.activeEntryId == null) &&
        usable(_waiting, (entries) => entries.isEmpty) &&
        usable(_requests, (requests) => requests.isEmpty);
  }

  /// Whether the server has confirmed everything shown.
  bool get isLive =>
      isReady && _state!.isLive && _waiting!.isLive && _requests!.isLive;

  String? get activeEntryId => _state?.value.activeEntryId;

  bool get isOnline => _state?.value.isOnline ?? true;

  /// Waiting entries in the order the server will call them.
  List<QueueEntry> get waiting => _waiting?.value ?? const [];

  PriorityRequest? requestOf(QueueEntry entry) =>
      _requests?.value[entry.priorityRequestId];

  /// Waiting entries whose request has this status. Patients who have left are
  /// not included, because they can no longer be decided on.
  List<QueueEntry> withReview(String status) => [
    for (final entry in waiting)
      if (requestOf(entry)?.status == status) entry,
  ];

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }
}
