import AudioToolbox
import Flutter

/// Rings for an incoming call. An alert sound follows the phone's own settings:
/// silent mode mutes it, the ringer volume applies, and it vibrates only if the
/// phone is set to. iOS does not let apps play the user's chosen ringtone.
final class Ringer {
  private static let shared = Ringer()
  private var sound: SystemSoundID = 0
  private var timer: Timer?

  static func register(with registrar: FlutterPluginRegistrar) {
    let key = registrar.lookupKey(forAsset: "assets/ringtone.wav")
    let url = Bundle.main.url(forResource: key, withExtension: nil)
    FlutterMethodChannel(name: "telequeue/ringer", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        switch call.method {
        case "start":
          shared.start(url)
          result(nil)
        case "stop":
          shared.stop()
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func start(_ url: URL?) {
    stop()
    if let url { AudioServicesCreateSystemSoundID(url as CFURL, &sound) }
    // Without the sound file it still vibrates.
    let alert = sound == 0 ? kSystemSoundID_Vibrate : sound
    AudioServicesPlayAlertSound(alert)
    // The sound lasts 3 seconds, including its pause.
    timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
      AudioServicesPlayAlertSound(alert)
    }
  }

  private func stop() {
    timer?.invalidate()
    timer = nil
    if sound != 0 { AudioServicesDisposeSystemSoundID(sound) }  // silences it at once
    sound = 0
  }
}
