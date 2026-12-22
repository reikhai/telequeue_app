import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/priority_service.dart';
import '../../services/queue_service.dart';

/// The doctor's live view of the queue, shared by every doctor tab.
class DoctorFeed extends ChangeNotifier {
  DoctorFeed(QueueService queue, PriorityService priority) {
    _changes = [
      _follow(queue.doctorState(), (value) => _state = value),
      _follow(queue.doctorWaitingList(), (value) => _waiting = value),
      _follow(priority.recentRequests(), (value) => _requests = value),
    ];
  }
  late final List<StreamSubscription<void>> _changes;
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
  PredictionModel? get model => _state?.value.model;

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
    for (final change in _changes) {
      change.cancel();
    }
    super.dispose();
  }
}
