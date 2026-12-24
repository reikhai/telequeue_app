import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'services/queue_service.dart';

/// Set by `flutter run --dart-define=USE_EMULATORS=true`.
const useEmulators = bool.fromEnvironment('USE_EMULATORS');

/// The Mac's network address, needed only on a real phone. See
/// `tools/phone_proxy.mjs`.
const _emulatorHost = String.fromEnvironment('EMULATOR_HOST');

/// The local video server's address as this device can reach it. The server
/// itself only knows the Mac's own address, which a real phone cannot use.
String reachableVideoUrl(String url) => useEmulators && _emulatorHost.isNotEmpty
    ? url.replaceFirst('//127.0.0.1:', '//$_emulatorHost:')
    : url;

/// Sends all Firebase traffic to the emulators on the development Mac.
Future<void> connectToEmulators() async {
  // The Android emulator reaches the host machine through this address.
  final host = _emulatorHost.isNotEmpty
      ? _emulatorHost
      : Platform.isAndroid
      ? '10.0.2.2'
      : 'localhost';
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  final functions = FirebaseFunctions.instanceFor(region: functionsRegion);
  // On a real phone the sign-in token crosses the local network over plain
  // HTTP, which the iOS library refuses by default. Only test accounts exist
  // here, and only iOS debug builds honor this.
  if (_emulatorHost.isNotEmpty) functions.allowInsecureTokenAttachment = true;
  functions.useFunctionsEmulator(host, 5001);
}
