import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// Must match the region in functions/src/index.ts.
const functionsRegion = 'asia-southeast1';

/// What a patient may know about the whole queue before joining.
class QueueSummary {
  const QueueSummary({required this.waitingCount, this.estimatedWaitMinutes});

  /// Patients waiting, not counting the one in a call.
  final int waitingCount;

  /// The server's estimate for someone who would join now, or null when it
  /// cannot give one. It is a preview and reserves nothing.
  final double? estimatedWaitMinutes;
}

class QueueEntry {
  const QueueEntry({
    required this.id,
    required this.state,
    required this.arrivalSequence,
    this.position,
    this.etaEmaMinutes,
    this.etaFixedMinutes,
    this.etaCalculatedAt,
    this.joinedAt,
    this.callStartedAt,
    this.callEndedAt,
    this.durationMinutes,
    this.isApproved = false,
    this.priorityRequestId,
  });

  final String id;

  /// WAITING, IN_CALL, COMPLETED or CANCELLED.
  final String state;
  final int arrivalSequence;
  final int? position;

  /// Estimated wait from the adaptive average. This is the one patients see.
  final double? etaEmaMinutes;

  /// Estimated wait from the fixed average, for comparison only.
  final double? etaFixedMinutes;
  final DateTime? etaCalculatedAt;
  final DateTime? joinedAt;
  final DateTime? callStartedAt;

  /// Set by the server when the call is completed.
  final DateTime? callEndedAt;
  final double? durationMinutes;

  /// Whether a doctor approved Priority Review for this entry.
  final bool isApproved;

  /// The entry's one Priority Review request, if made.
  final String? priorityRequestId;

  /// A synthetic label. Never show a name, email address or UID.
  String get label => 'P${'$arrivalSequence'.padLeft(3, '0')}';
}

/// The doctor's shared state. Patients cannot read it.
class DoctorState {
  const DoctorState({this.activeEntryId, this.model});

  /// ID of the entry in a call, or null.
  final String? activeEntryId;
  final PredictionModel? model;
}

/// The server's waiting-time model. Read-only: only a completed call moves
/// [emaMeanMin].
class PredictionModel {
  const PredictionModel({
    required this.baselineMeanMin,
    required this.emaMeanMin,
    required this.alpha,
    required this.completedCallCount,
  });
  final double baselineMeanMin;
  final double emaMeanMin;
  final double alpha;
  final int completedCallCount;
}

/// A value from Firestore. When [isLive] is false it is a saved copy that the
/// server has not confirmed, so it may be out of date.
class Live<T> {
  const Live(this.value, {this.isLive = true});
  final T value;
  final bool isLive;
}

/// A queue action failed. [message] is safe to show to the user.
class QueueException implements Exception {
  const QueueException(this.message);
  final String message;
}

/// Queue reads and actions. An interface so tests can run without Firebase.
abstract interface class QueueService {
  /// Patient: ID of their WAITING or IN_CALL entry, or null.
  Stream<Live<String?>> myMarker(String uid);

  /// Patient: their own entry.
  Stream<Live<QueueEntry?>> myEntry(String entryId);

  /// Everyone: the queue's totals, or null before the first queue event.
  Stream<Live<QueueSummary?>> queueSummary();

  /// Doctor: waiting entries in the order the server will call them.
  Stream<Live<List<QueueEntry>>> doctorWaitingList();

  /// Doctor: the active call and the waiting-time model.
  Stream<Live<DoctorState>> doctorState();

  /// Doctor: the latest completed calls, newest first.
  Stream<Live<List<QueueEntry>>> completedCalls();

  Future<void> joinQueue();
  Future<void> cancelQueue();
  Future<void> callNext();
  Future<void> completeCall();
}

class FirebaseQueueService implements QueueService {
  final _firestore = FirebaseFirestore.instance;

  @override
  Stream<Live<String?>> myMarker(String uid) => watchDocument(
    'activeQueueByPatient/$uid',
    (doc) => doc.data()?['entryId'] as String?,
  );

  @override
  Stream<Live<QueueEntry?>> myEntry(String entryId) => watchDocument(
    'queueEntries/$entryId',
    (doc) => doc.exists ? _toEntry(doc.id, doc.data()!) : null,
  );

  @override
  Stream<Live<QueueSummary?>> queueSummary() =>
      watchDocument('queueSummary/mainDoctor', (doc) {
        final data = doc.data();
        return data == null
            ? null
            : QueueSummary(
                waitingCount: data['waitingCount'] as int? ?? 0,
                estimatedWaitMinutes:
                    (data['estimatedWaitForNewArrival'] as num?)?.toDouble(),
              );
      });

  @override
  Stream<Live<DoctorState>> doctorState() =>
      watchDocument('systemState/mainDoctor', (doc) {
        final data = doc.data();
        final model = data?['prediction'] as Map<String, dynamic>?;
        return DoctorState(
          activeEntryId: data?['activeEntryId'] as String?,
          model: model == null
              ? null
              : PredictionModel(
                  baselineMeanMin: (model['baselineMeanMin'] as num).toDouble(),
                  emaMeanMin: (model['emaMeanMin'] as num).toDouble(),
                  alpha: (model['alpha'] as num).toDouble(),
                  completedCallCount: model['completedCallCount'] as int,
                ),
        );
      });

  @override
  Stream<Live<List<QueueEntry>>> doctorWaitingList() => _firestore
      .collection('queueEntries')
      .where('state', isEqualTo: 'WAITING')
      .orderBy('position')
      .snapshots(includeMetadataChanges: true)
      .map(
        (query) => Live([
          for (final doc in query.docs) _toEntry(doc.id, doc.data()),
        ], isLive: !query.metadata.isFromCache),
      );

  // Only a completed call has an end time, and entries without one sort last.
  @override
  Stream<Live<List<QueueEntry>>> completedCalls() => _firestore
      .collection('queueEntries')
      .orderBy('callEndedAt', descending: true)
      .limit(50)
      .snapshots(includeMetadataChanges: true)
      .map(
        (query) => Live([
          for (final doc in query.docs)
            if (doc.data()['callEndedAt'] != null) _toEntry(doc.id, doc.data()),
        ], isLive: !query.metadata.isFromCache),
      );

  QueueEntry _toEntry(String id, Map<String, dynamic> data) => QueueEntry(
    id: id,
    state: data['state'] as String,
    arrivalSequence: data['arrivalSequence'] as int,
    position: data['position'] as int?,
    etaEmaMinutes: (data['etaEmaMinutes'] as num?)?.toDouble(),
    etaFixedMinutes: (data['etaFixedMinutes'] as num?)?.toDouble(),
    etaCalculatedAt: (data['etaCalculatedAt'] as Timestamp?)?.toDate(),
    joinedAt: (data['joinedAt'] as Timestamp?)?.toDate(),
    callStartedAt: (data['callStartedAt'] as Timestamp?)?.toDate(),
    callEndedAt: (data['callEndedAt'] as Timestamp?)?.toDate(),
    durationMinutes: (data['durationMinutes'] as num?)?.toDouble(),
    isApproved: data['priorityTier'] == 'APPROVED',
    priorityRequestId: data['priorityRequestId'] as String?,
  );

  @override
  Future<void> joinQueue() => callFunction('joinQueue');

  @override
  Future<void> cancelQueue() => callFunction('cancelQueue');

  @override
  Future<void> callNext() => callFunction('callNext');

  @override
  Future<void> completeCall() => callFunction('completeCall');
}

/// Follows one document, marking values the server has not confirmed.
Stream<Live<T>> watchDocument<T>(
  String path,
  T Function(DocumentSnapshot<Map<String, dynamic>>) convert,
) => FirebaseFirestore.instance
    .doc(path)
    .snapshots(includeMetadataChanges: true)
    .map((doc) => Live(convert(doc), isLive: !doc.metadata.isFromCache));

/// Calls a Cloud Function, turning failures into a [QueueException].
Future<Object?> callFunction(String name, [Map<String, Object>? data]) async {
  try {
    final result = await FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable(name)
        .call<Object?>(data);
    return result.data;
  } on FirebaseFunctionsException catch (e) {
    throw QueueException(switch (e.code) {
      // Written by our own functions, so safe to show.
      'already-exists' ||
      'failed-precondition' ||
      'permission-denied' ||
      'resource-exhausted' => e.message ?? 'That action is not allowed.',
      'not-found' when name == 'cancelQueue' => 'You are not in the queue.',
      _ when name == 'getVideoToken' => 'Video is not available right now.',
      _ => 'Could not reach the queue. Please try again.',
    });
  }
}
