import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models/spatial_audio_capabilities.dart';
import 'models/spatial_audio_config.dart';
import 'models/spatial_audio_event.dart';
import 'models/spatial_vector3.dart';
import 'spatial_audio_platform_interface.dart';

/// MethodChannel / EventChannel implementation of [SpatialAudioPlatform].
class MethodChannelSpatialAudio extends SpatialAudioPlatform {
  /// Creates a [MethodChannelSpatialAudio].
  MethodChannelSpatialAudio();

  /// Control MethodChannel name.
  static const String methodChannelName =
      'com.samderlust.spatial_audio_flutter/control';

  /// Route, interruption, completion, and error EventChannel name.
  static const String eventChannelName =
      'com.samderlust.spatial_audio_flutter/events';

  /// MethodChannel exposed for testing.
  @visibleForTesting
  final MethodChannel methodChannel = const MethodChannel(methodChannelName);

  /// EventChannel exposed for testing.
  @visibleForTesting
  final EventChannel eventChannel = const EventChannel(eventChannelName);

  late final StreamController<SpatialAudioEvent> _eventController =
      StreamController<SpatialAudioEvent>.broadcast(
        onListen: _ensureEventSubscription,
        onCancel: _cancelEventSubscriptionIfIdle,
      );

  StreamSubscription<dynamic>? _eventSubscription;
  int _fallbackIdCounter = 0;

  @override
  Future<bool> initialize({
    SpatialAudioConfig config = const SpatialAudioConfig(),
  }) async {
    try {
      final ok = await methodChannel.invokeMethod<bool>(
        'initialize',
        config.toMap(),
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> start() async {
    try {
      final ok = await methodChannel.invokeMethod<bool>('start');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await methodChannel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // No-op on unsupported targets.
    } on PlatformException {
      // No-op if already stopped.
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await methodChannel.invokeMethod<void>('dispose');
    } on MissingPluginException {
      // No-op on unsupported targets.
    } on PlatformException {
      // No-op if already disposed.
    }
    final sub = _eventSubscription;
    _eventSubscription = null;
    await sub?.cancel();
  }

  @override
  Future<SpatialAudioCapabilities> getCapabilities() async {
    try {
      final raw = await methodChannel.invokeMapMethod<String, dynamic>(
        'getCapabilities',
      );
      if (raw != null) {
        return SpatialAudioCapabilities.fromMap(raw);
      }
    } on MissingPluginException {
      // Expected on unsupported targets or tests without native plugin.
    } on PlatformException {
      // Fall back to unsupported capabilities snapshot.
    }
    return SpatialAudioCapabilities.unsupported;
  }

  @override
  Future<void> setListenerPosition(SpatialVector3 position) async {
    await _invokeVoid('setListenerPosition', position.toMap());
  }

  @override
  Future<void> setListenerOrientation({
    double pitchDeg = 0.0,
    double rollDeg = 0.0,
    double yawDeg = 0.0,
  }) async {
    await _invokeVoid('setListenerOrientation', <String, dynamic>{
      'pitchDeg': pitchDeg,
      'rollDeg': rollDeg,
      'yawDeg': yawDeg,
    });
  }

  @override
  Future<void> setReverb(SpatialReverbConfig reverb) async {
    await _invokeVoid('setReverb', reverb.toMap());
  }

  @override
  Future<void> setDistanceAttenuation(
    SpatialDistanceAttenuation attenuation,
  ) async {
    await _invokeVoid('setDistanceAttenuation', attenuation.toMap());
  }

  @override
  Future<String> loadFile(
    String path, {
    String? id,
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) async {
    try {
      final sourceId = await methodChannel.invokeMethod<String>('loadFile', {
        'path': path,
        if (id != null) 'id': id,
        'position': position.toMap(),
        'volume': volume.clamp(0.0, 1.0),
        'loop': loop,
        'spatialize': spatialize,
      });
      return sourceId ?? id ?? _nextFallbackId();
    } on MissingPluginException {
      return id ?? _nextFallbackId();
    }
  }

  @override
  Future<String> loadBytes(
    Uint8List bytes, {
    String? id,
    String fileExtension = 'wav',
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) async {
    try {
      final sourceId = await methodChannel.invokeMethod<String>('loadBytes', {
        'bytes': bytes,
        if (id != null) 'id': id,
        'fileExtension': fileExtension,
        'position': position.toMap(),
        'volume': volume.clamp(0.0, 1.0),
        'loop': loop,
        'spatialize': spatialize,
      });
      return sourceId ?? id ?? _nextFallbackId();
    } on MissingPluginException {
      return id ?? _nextFallbackId();
    }
  }

  @override
  Future<void> removeAllSources() async {
    await _invokeVoid('removeAllSources');
  }

  @override
  Future<void> playSource(String id, {bool? loop}) async {
    await _invokeVoid('playSource', <String, dynamic>{
      'id': id,
      if (loop != null) 'loop': loop,
    });
  }

  @override
  Future<void> pauseSource(String id) async {
    await _invokeVoid('pauseSource', <String, dynamic>{'id': id});
  }

  @override
  Future<void> stopSource(String id) async {
    await _invokeVoid('stopSource', <String, dynamic>{'id': id});
  }

  @override
  Future<void> setSourcePosition(String id, SpatialVector3 position) async {
    await _invokeVoid('setSourcePosition', <String, dynamic>{
      'id': id,
      ...position.toMap(),
    });
  }

  @override
  Future<void> setSourceVolume(String id, double volume) async {
    await _invokeVoid('setSourceVolume', <String, dynamic>{
      'id': id,
      'volume': volume.clamp(0.0, 1.0),
    });
  }

  @override
  Future<void> setSourceRate(String id, double rate) async {
    await _invokeVoid('setSourceRate', <String, dynamic>{
      'id': id,
      'rate': rate.clamp(0.25, 4.0),
    });
  }

  @override
  Future<void> setSourceObstruction(String id, double dB) async {
    await _invokeVoid('setSourceObstruction', <String, dynamic>{
      'id': id,
      'dB': dB.clamp(-100.0, 0.0),
    });
  }

  @override
  Future<void> setSourceOcclusion(String id, double dB) async {
    await _invokeVoid('setSourceOcclusion', <String, dynamic>{
      'id': id,
      'dB': dB.clamp(-100.0, 0.0),
    });
  }

  @override
  Future<void> setSourceRenderingAlgorithm(
    String id,
    SpatialRenderingAlgorithm algorithm,
  ) async {
    await _invokeVoid('setSourceRenderingAlgorithm', <String, dynamic>{
      'id': id,
      'algorithm': algorithm.wireValue,
    });
  }

  @override
  Future<void> removeSource(String id) async {
    await _invokeVoid('removeSource', <String, dynamic>{'id': id});
  }

  @override
  Stream<SpatialAudioEvent> get eventStream => _eventController.stream;

  Future<void> _invokeVoid(String method, [Map<String, dynamic>? args]) async {
    try {
      await methodChannel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // No-op on unsupported targets or widget tests without native plugin.
    }
  }

  String _nextFallbackId() => 'source_${++_fallbackIdCounter}';

  void _ensureEventSubscription() {
    if (_eventSubscription != null || _eventController.isClosed) {
      return;
    }
    try {
      _eventSubscription = eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is! Map || _eventController.isClosed) {
            return;
          }
          _eventController.add(
            SpatialAudioEvent.fromMap(Map<String, dynamic>.from(event)),
          );
        },
        onError: (Object error) {
          if (_eventController.isClosed) {
            return;
          }
          if (error is PlatformException) {
            _eventController.add(
              SpatialAudioErrorEvent(
                code: error.code,
                message: error.message ?? error.toString(),
              ),
            );
          } else {
            _eventController.add(
              SpatialAudioErrorEvent(
                code: 'event_stream_error',
                message: error.toString(),
              ),
            );
          }
        },
        cancelOnError: false,
      );
    } on MissingPluginException {
      // Expected on unsupported targets or widget tests.
    }
  }

  Future<void> _cancelEventSubscriptionIfIdle() async {
    if (_eventController.hasListener) {
      return;
    }
    final sub = _eventSubscription;
    _eventSubscription = null;
    await sub?.cancel();
  }
}
