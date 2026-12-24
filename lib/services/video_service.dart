import 'package:flutter/widgets.dart';
import 'package:livekit_client/livekit_client.dart';

import '../emulators.dart';
import 'queue_service.dart';

enum VideoStatus { connecting, connected, reconnecting, lost, failed }

abstract interface class VideoService {
  /// Prepares the video room of the active call [entryId]. The server decides
  /// whether this user may join.
  VideoSession open(String entryId);

  /// Asks the server to start the call's clock. It does so once, and only when
  /// it finds both people connected. Otherwise this throws.
  Future<void> markConnected(String entryId);
}

/// One person's connection to a video room. It carries media only: connecting,
/// leaving or losing it never changes the queue or ends the consultation.
abstract class VideoSession extends ChangeNotifier {
  VideoStatus get status;

  /// Why [status] is failed, safe to show.
  String? get error;

  /// Why the camera or microphone could not be used, safe to show.
  String? get deviceError;
  bool get microphoneOn;
  bool get cameraOn;
  bool get otherJoined;

  /// The other person's video, or null while there is none.
  Widget? buildRemoteVideo();
  Widget? buildLocalVideo();

  /// Connects, or reconnects after [VideoStatus.lost] or a failure.
  Future<void> connect();
  Future<void> setMicrophone(bool on);
  Future<void> setCamera(bool on);

  /// Changes between the front and back cameras.
  Future<void> switchCamera();
  Future<void> leave();
}

class LiveKitVideoService implements VideoService {
  @override
  VideoSession open(String entryId) => _LiveKitSession(entryId);

  @override
  Future<void> markConnected(String entryId) =>
      callFunction('markConnected', {'entryId': entryId});
}

class _LiveKitSession extends VideoSession {
  _LiveKitSession(this._entryId);
  final String _entryId;

  Room? _room;
  EventsListener<RoomEvent>? _events;
  bool _disposed = false;
  bool _usingFrontCamera = true;

  @override
  VideoStatus status = VideoStatus.connecting;
  @override
  String? error;
  @override
  String? deviceError;

  LocalParticipant? get _me => _room?.localParticipant;
  RemoteParticipant? get _other => _room?.remoteParticipants.values.firstOrNull;

  @override
  bool get microphoneOn => _me?.isMicrophoneEnabled() ?? false;
  @override
  bool get cameraOn => _me?.isCameraEnabled() ?? false;
  @override
  bool get otherJoined => _other != null;

  @override
  Widget? buildRemoteVideo() => _video(_other, VideoViewFit.contain);
  @override
  Widget? buildLocalVideo() => _video(_me, VideoViewFit.cover);

  Widget? _video(Participant? participant, VideoViewFit fit) {
    for (final publication
        in participant?.videoTrackPublications ??
            const <TrackPublication<Track>>[]) {
      final track = publication.track;
      if (track is VideoTrack && !publication.muted) {
        return VideoTrackRenderer(track, fit: fit, key: ValueKey(track.sid));
      }
    }
    return null;
  }

  void _update([VideoStatus? next]) {
    if (_disposed) return;
    if (next != null) status = next;
    notifyListeners();
  }

  @override
  Future<void> connect() async {
    error = null;
    deviceError = null;
    _usingFrontCamera = true;
    _update(VideoStatus.connecting);
    await _close();
    try {
      // A new token each time: they last only a few minutes.
      final access = await callFunction('getVideoToken', {'entryId': _entryId});
      final {'url': String url, 'token': String token} =
          Map<String, dynamic>.from(access! as Map);
      if (_disposed) return;
      final room = _room = Room(
        roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true),
      );
      room.addListener(_update);
      _events = room.createListener()
        ..on<RoomReconnectingEvent>((_) => _update(VideoStatus.reconnecting))
        ..on<RoomReconnectedEvent>((_) => _update(VideoStatus.connected))
        ..on<RoomDisconnectedEvent>((_) => _update(VideoStatus.lost));
      await room.connect(reachableVideoUrl(url), token);
      if (_disposed) return await _close();
    } on QueueException catch (e) {
      error = e.message;
      return _update(VideoStatus.failed);
    } catch (e) {
      debugPrint('Video connection failed: ${e.runtimeType}');
      await _close();
      error = 'Could not connect to the video room.';
      return _update(VideoStatus.failed);
    }
    _update(VideoStatus.connected);
    // Without a camera or microphone, the person can still see and hear.
    await setMicrophone(true);
    await setCamera(true);
  }

  @override
  Future<void> setMicrophone(bool on) =>
      _setDevice('Microphone', () => _me?.setMicrophoneEnabled(on));

  @override
  Future<void> setCamera(bool on) =>
      _setDevice('Camera', () => _me?.setCameraEnabled(on));

  @override
  Future<void> switchCamera() => _setDevice('Camera', () async {
    final track = _me?.videoTrackPublications.firstOrNull?.track;
    if (track is! LocalVideoTrack) return;
    await track.setCameraPosition(
      _usingFrontCamera ? CameraPosition.back : CameraPosition.front,
    );
    _usingFrontCamera = !_usingFrontCamera;
  });

  Future<void> _setDevice(String name, Future<void>? Function() change) async {
    try {
      await change();
      if (deviceError?.startsWith(name) ?? false) deviceError = null;
    } catch (e) {
      debugPrint('$name could not be changed: ${e.runtimeType}');
      deviceError =
          '$name unavailable. Allow it for TeleQueue in your device settings, '
          'then try again. Your consultation is not affected.';
    }
    _update();
  }

  @override
  Future<void> leave() => _close();

  Future<void> _close() async {
    final (room, events) = (_room, _events);
    _room = null;
    _events = null;
    // Stop listening first, so leaving on purpose is not reported as lost.
    room?.removeListener(_update);
    await events?.dispose();
    await room?.disconnect();
    await room?.dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    _close();
    super.dispose();
  }
}
