import 'package:flutter/services.dart';

import 'queue_service.dart';

/// Shows and saves PDFs with the phone's own screens.
abstract final class PdfFiles {
  static const channel = MethodChannel('telequeue/pdf');

  static Future<void> view(String name, Uint8List bytes) =>
      _send('view', name, bytes, 'This phone has no app that opens PDFs.');

  /// Lets the user choose where to save it. Returns false if they close that.
  static Future<bool> save(String name, Uint8List bytes) async =>
      await _send('save', name, bytes, 'The PDF could not be saved.') ?? false;

  static Future<bool?> _send(
    String method,
    String name,
    Uint8List bytes,
    String failure,
  ) async {
    try {
      return await channel.invokeMethod<bool>(method, {
        'name': name,
        'bytes': bytes,
      });
    } on PlatformException catch (_) {
      throw QueueException(failure);
    }
  }
}
