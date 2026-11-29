import 'dart:async';

import 'package:flutter/services.dart';

import 'models/spatial_audio_capabilities.dart';
import 'models/spatial_audio_config.dart';
import 'models/spatial_audio_event.dart';
import 'models/spatial_vector3.dart';
import 'spatial_audio_platform_interface.dart';
import 'spatial_audio_source.dart';

/// High-level 3D spatial audio engine backed by Apple's `AVAudioEngine` and
/// `AVAudioEnvironmentNode`.
class SpatialAudioEngine {
  /// Creates a [SpatialAudioEngine] instance.
  ///
  /// An optional [platform] override can be passed for unit testing.
  SpatialAudioEngine({SpatialAudioPlatform? platform})
    : this._(platform: platform);

  SpatialAudioEngine._({
    SpatialAudioPlatform? platform,
    bool isSingleton = false,
  }) : _platform = platform ?? SpatialAudioPlatform.instance,
       _isSingleton = isSingleton {
    _eventController = StreamController<SpatialAudioEvent>.broadcast(
      onListen: _ensureEventSubscription,
      onCancel: _cancelEventSubscriptionIfIdle,
    );
  }

  /// Shared default singleton instance.
  static final SpatialAudioEngine instance = SpatialAudioEngine._(
    isSingleton: true,
  );

  final SpatialAudioPlatform _platform;
  final bool _isSingleton;
  final Map<String, SpatialAudioSource> _sources =
      <String, SpatialAudioSource>{};

  late final StreamController<SpatialAudioEvent> _eventController;
  StreamSubscription<SpatialAudioEvent>? _platformEventSub;
  bool _disposed = false;

  /// Active loaded sources keyed by source ID.
  Map<String, SpatialAudioSource> get sources =>
      Map<String, SpatialAudioSource>.unmodifiable(_sources);

  /// Broadcast stream of audio route, interruption, completion, and error events.
  Stream<SpatialAudioEvent> get eventStream => _eventController.stream;

  /// Initializes the native audio engine and audio session with [config].
  Future<bool> initialize({
    SpatialAudioConfig config = const SpatialAudioConfig(),
  }) {
    return _platform.initialize(config: config);
  }

  /// Starts the native audio engine graph.
  Future<bool> start() => _platform.start();

  /// Stops the native audio engine graph without removing loaded sources.
  Future<void> stop() => _platform.stop();

  /// Stops the engine, removes all sources, and releases resources.
  ///
  /// On [SpatialAudioEngine.instance], [eventStream] remains open and reusable
  /// after [dispose].
  Future<void> dispose() async {
    _markAllSourcesRemoved();
    await _platform.dispose();
    await _platformEventSub?.cancel();
    _platformEventSub = null;
    if (!_isSingleton && !_disposed) {
      _disposed = true;
      await _eventController.close();
    }
  }

  /// Queries device spatial audio capabilities and active output route.
  Future<SpatialAudioCapabilities> getCapabilities() =>
      _platform.getCapabilities();

  /// Sets the listener's 3D position in right-handed meters.
  Future<void> setListenerPosition(SpatialVector3 position) =>
      _platform.setListenerPosition(position);

  /// Sets the listener's head orientation in degrees (`pitchDeg`, `rollDeg`, `yawDeg`).
  ///
  /// Sign conventions match `airpods_motion_flutter`'s `HeadphoneMotionSample`:
  /// - `pitchDeg`: `+Up / -Down`
  /// - `rollDeg`: `+Tilt Right / -Tilt Left`
  /// - `yawDeg`: `-Left / +Right`
  Future<void> setListenerOrientation({
    double pitchDeg = 0.0,
    double rollDeg = 0.0,
    double yawDeg = 0.0,
  }) {
    return _platform.setListenerOrientation(
      pitchDeg: pitchDeg,
      rollDeg: rollDeg,
      yawDeg: yawDeg,
    );
  }

  /// Updates the environment reverb configuration.
  Future<void> setReverb(SpatialReverbConfig reverb) =>
      _platform.setReverb(reverb);

  /// Updates the environment distance attenuation curve and bounds.
  Future<void> setDistanceAttenuation(SpatialDistanceAttenuation attenuation) =>
      _platform.setDistanceAttenuation(attenuation);

  /// Loads a Flutter asset at [assetKey] by reading its bytes via [bundle]
  /// (defaulting to [rootBundle]) and forwarding them to [loadBytes].
  Future<SpatialAudioSource> loadAsset(
    String assetKey, {
    String? id,
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
    AssetBundle? bundle,
  }) async {
    final data = await (bundle ?? rootBundle).load(assetKey);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final extension = _extractExtension(assetKey);
    return loadBytes(
      bytes,
      id: id,
      fileExtension: extension,
      position: position,
      volume: volume,
      loop: loop,
      spatialize: spatialize,
    );
  }

  /// Loads an audio file from [path] on disk.
  Future<SpatialAudioSource> loadFile(
    String path, {
    String? id,
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) async {
    final sourceId = await _platform.loadFile(
      path,
      id: id,
      position: position,
      volume: volume.clamp(0.0, 1.0),
      loop: loop,
      spatialize: spatialize,
    );
    return _registerSource(sourceId, position);
  }

  /// Loads encoded audio [bytes] into the native engine.
  Future<SpatialAudioSource> loadBytes(
    Uint8List bytes, {
    String? id,
    String fileExtension = 'wav',
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) async {
    final normalizedExt =
        fileExtension.startsWith('.')
            ? fileExtension.substring(1)
            : fileExtension;
    final sourceId = await _platform.loadBytes(
      bytes,
      id: id,
      fileExtension: normalizedExt.isEmpty ? 'wav' : normalizedExt,
      position: position,
      volume: volume.clamp(0.0, 1.0),
      loop: loop,
      spatialize: spatialize,
    );
    return _registerSource(sourceId, position);
  }

  /// Removes all loaded audio sources from the engine.
  Future<void> removeAllSources() async {
    _markAllSourcesRemoved();
    await _platform.removeAllSources();
  }

  void _markAllSourcesRemoved() {
    for (final source in _sources.values) {
      source.markRemoved();
    }
    _sources.clear();
  }

  SpatialAudioSource _registerSource(String id, SpatialVector3 position) {
    final source = SpatialAudioSource(
      id: id,
      platform: _platform,
      initialPosition: position,
      onRemoved: _sources.remove,
    );
    _sources[id] = source;
    return source;
  }

  static String _extractExtension(String path) {
    final dotIndex = path.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == path.length - 1) {
      return 'wav';
    }
    final slashIndex = path.lastIndexOf('/');
    if (slashIndex > dotIndex) {
      return 'wav';
    }
    return path.substring(dotIndex + 1).toLowerCase();
  }

  void _ensureEventSubscription() {
    if (_disposed) {
      return;
    }
    _platformEventSub ??= _platform.eventStream.listen(
      (event) {
        if (!_disposed && !_eventController.isClosed) {
          _eventController.add(event);
        }
      },
      onError: (Object error) {
        if (!_disposed && !_eventController.isClosed) {
          _eventController.add(
            SpatialAudioErrorEvent(
              code: 'stream_error',
              message: error.toString(),
            ),
          );
        }
      },
    );
  }

  Future<void> _cancelEventSubscriptionIfIdle() async {
    if (_eventController.hasListener) {
      return;
    }
    await _platformEventSub?.cancel();
    _platformEventSub = null;
  }
}
