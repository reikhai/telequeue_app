import 'package:flutter/services.dart';

/// Rings and vibrates for an incoming call until stopped. The phone decides
/// what is heard and felt, from its own silent, volume and vibration settings.
abstract final class Ringer {
  static const channel = MethodChannel('telequeue/ringer');

  static Future<void> start() => _send('start');
  static Future<void> stop() => _send('stop');

  static Future<void> _send(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on PlatformException catch (_) {
      // The call is on screen, so a missing sound must not get in its way.
    } on MissingPluginException catch (_) {
      // A platform without a ringer.
    }
  }
}
