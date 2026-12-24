import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'queue_service.dart';

/// Must stay on every certificate screen and PDF page.
const sampleNotice = 'SAMPLE — NOT VALID FOR OFFICIAL USE';

/// What is recorded about a simulated medical certificate. Not a real one.
class SampleMc {
  const SampleMc({
    required this.entryId,
    required this.certificateId,
    required this.leaveStart,
    required this.leaveEnd,
    required this.issuedAt,
  });

  /// The completed consultation. Each has one certificate at most.
  final String entryId;
  final String certificateId;
  final DateTime leaveStart;
  final DateTime leaveEnd;
  final DateTime issuedAt;
}

/// Simulated medical certificates. They never change the queue, a
/// consultation or the waiting-time model.
abstract interface class SampleMcService {
  /// Doctor: the consultation's certificate, or null before it is issued.
  Stream<Live<SampleMc?>> certificateOf(String entryId);

  /// Patient: their own certificates, newest first.
  Stream<Live<List<SampleMc>>> myCertificates(String uid);

  /// Doctor: creates the PDF. Asking again never creates a second one.
  Future<void> issue(
    String entryId, {
    required String reason,
    required DateTime leaveStart,
    required DateTime leaveEnd,
  });

  /// Patient: their own PDF. The server checks whose it is every time.
  Future<({String name, Uint8List bytes})> download(String entryId);
}

class FirebaseSampleMcService implements SampleMcService {
  static const _collection = 'simulatedMedicalCertificates';

  @override
  Stream<Live<SampleMc?>> certificateOf(String entryId) => watchDocument(
    '$_collection/$entryId',
    (doc) => doc.exists ? _toCertificate(doc.id, doc.data()!) : null,
  );

  @override
  Stream<Live<List<SampleMc>>> myCertificates(String uid) => FirebaseFirestore
      .instance
      .collection(_collection)
      .where('patientId', isEqualTo: uid)
      .snapshots(includeMetadataChanges: true)
      .map(
        (query) => Live(
          [for (final doc in query.docs) _toCertificate(doc.id, doc.data())]
            ..sort((a, b) => b.issuedAt.compareTo(a.issuedAt)),
          isLive: !query.metadata.isFromCache,
        ),
      );

  @override
  Future<void> issue(
    String entryId, {
    required String reason,
    required DateTime leaveStart,
    required DateTime leaveEnd,
  }) => callFunction('issueSampleMc', {
    'entryId': entryId,
    'reason': reason,
    'leaveStartDate': _date(leaveStart),
    'leaveEndDate': _date(leaveEnd),
  });

  @override
  Future<({String name, Uint8List bytes})> download(String entryId) async {
    final file =
        await callFunction('getSampleMcDownload', {'entryId': entryId}) as Map;
    return (
      name: file['fileName'] as String,
      bytes: base64Decode(file['pdfBase64'] as String),
    );
  }

  SampleMc _toCertificate(String id, Map<String, dynamic> data) => SampleMc(
    entryId: id,
    certificateId: data['certificateId'] as String,
    leaveStart: DateTime.parse(data['leaveStartDate'] as String),
    leaveEnd: DateTime.parse(data['leaveEndDate'] as String),
    issuedAt: (data['issuedAt'] as Timestamp).toDate(),
  );

  /// A calendar date with no time, such as 2026-12-23.
  static String _date(DateTime day) => day.toIso8601String().substring(0, 10);
}
