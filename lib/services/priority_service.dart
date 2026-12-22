import 'package:cloud_firestore/cloud_firestore.dart';

import 'queue_service.dart';

class PriorityRequest {
  const PriorityRequest({
    required this.status,
    this.requestedAt,
    this.decidedAt,
  });

  /// PENDING, APPROVED or REJECTED.
  final String status;
  final DateTime? requestedAt;
  final DateTime? decidedAt;
}

/// Priority Review requests. They carry no reason or medical text.
abstract interface class PriorityService {
  /// Patient: asks for a review of their own waiting entry.
  Future<void> requestPriority();

  /// Doctor: decides a pending request.
  Future<void> reviewPriority(String requestId, {required bool approve});

  /// Patient: their own request.
  Stream<Live<PriorityRequest?>> watchRequest(String requestId);

  /// Doctor: recent requests by ID. This can include patients who have since
  /// left the queue, so match it against the waiting list.
  Stream<Live<Map<String, PriorityRequest>>> recentRequests();
}

class FirebasePriorityService implements PriorityService {
  @override
  Future<void> requestPriority() => callFunction('requestPriority');

  @override
  Future<void> reviewPriority(String requestId, {required bool approve}) =>
      callFunction('reviewPriority', {
        'requestId': requestId,
        'decision': approve ? 'APPROVED' : 'REJECTED',
      });

  @override
  Stream<Live<PriorityRequest?>> watchRequest(String requestId) =>
      watchDocument('priorityRequests/$requestId', (doc) {
        final data = doc.data();
        return data == null ? null : _toRequest(data);
      });

  // Far more than the 30 patients who can wait at once, each with one request.
  @override
  Stream<Live<Map<String, PriorityRequest>>> recentRequests() =>
      FirebaseFirestore.instance
          .collection('priorityRequests')
          .orderBy('requestedAt', descending: true)
          .limit(200)
          .snapshots(includeMetadataChanges: true)
          .map(
            (query) => Live({
              for (final doc in query.docs) doc.id: _toRequest(doc.data()),
            }, isLive: !query.metadata.isFromCache),
          );

  PriorityRequest _toRequest(Map<String, dynamic> data) => PriorityRequest(
    status: data['status'] as String,
    requestedAt: (data['requestedAt'] as Timestamp?)?.toDate(),
    decidedAt: (data['decidedAt'] as Timestamp?)?.toDate(),
  );
}
