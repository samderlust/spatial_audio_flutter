import 'dart:typed_data';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'method_channel_spatial_audio.dart';
import 'models/spatial_audio_capabilities.dart';
import 'models/spatial_audio_config.dart';
import 'models/spatial_audio_event.dart';
import 'models/spatial_vector3.dart';

/// Platform interface that platform-specific implementations of
/// `spatial_audio_flutter` must extend.
abstract class SpatialAudioPlatform extends PlatformInterface {
  /// Constructs a [SpatialAudioPlatform].
  SpatialAudioPlatform() : super(token: _token);

  static final Object _token = Object();

  static SpatialAudioPlatform _instance = MethodChannelSpatialAudio();

  /// The default instance of [SpatialAudioPlatform] to use.
  static SpatialAudioPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [SpatialAudioPlatform].
  static set instance(SpatialAudioPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Initializes the native audio engine and audio session with [config].
  Future<bool> initialize({
    SpatialAudioConfig config = const SpatialAudioConfig(),
  }) {
    throw UnimplementedError('initialize() has not been implemented.');
  }

  /// Starts the native audio engine.
  Future<bool> start() {
    throw UnimplementedError('start() has not been implemented.');
  }

  /// Stops the native audio engine without removing loaded sources.
  Future<void> stop() {
    throw UnimplementedError('stop() has not been implemented.');
  }

  /// Stops the engine, removes all sources, and releases native resources.
  Future<void> dispose() {
    throw UnimplementedError('dispose() has not been implemented.');
  }

  /// Queries device spatial audio support and active audio output route.
  Future<SpatialAudioCapabilities> getCapabilities() {
    throw UnimplementedError('getCapabilities() has not been implemented.');
  }

  /// Sets the 3D position of the listener in meters.
  Future<void> setListenerPosition(SpatialVector3 position) {
    throw UnimplementedError('setListenerPosition() has not been implemented.');
  }

  /// Sets the listener's head orientation in degrees (`pitchDeg`, `rollDeg`, `yawDeg`).
  Future<void> setListenerOrientation({
    double pitchDeg = 0.0,
    double rollDeg = 0.0,
    double yawDeg = 0.0,
  }) {
    throw UnimplementedError(
      'setListenerOrientation() has not been implemented.',
    );
  }

  /// Updates the environment reverb configuration.
  Future<void> setReverb(SpatialReverbConfig reverb) {
    throw UnimplementedError('setReverb() has not been implemented.');
  }

  /// Updates the environment distance attenuation curve and bounds.
  Future<void> setDistanceAttenuation(SpatialDistanceAttenuation attenuation) {
    throw UnimplementedError(
      'setDistanceAttenuation() has not been implemented.',
    );
  }

  /// Loads an audio file at [path] into the spatial engine and returns its source ID.
  Future<String> loadFile(
    String path, {
    String? id,
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) {
    throw UnimplementedError('loadFile() has not been implemented.');
  }

  /// Loads raw encoded audio [bytes] into the spatial engine and returns its source ID.
  Future<String> loadBytes(
    Uint8List bytes, {
    String? id,
    String fileExtension = 'wav',
    SpatialVector3 position = SpatialVector3.zero,
    double volume = 1.0,
    bool loop = false,
    bool spatialize = true,
  }) {
    throw UnimplementedError('loadBytes() has not been implemented.');
  }

  /// Removes all loaded audio sources from the engine.
  Future<void> removeAllSources() {
    throw UnimplementedError('removeAllSources() has not been implemented.');
  }

  /// Starts or resumes playback for source [id].
  Future<void> playSource(String id, {bool? loop}) {
    throw UnimplementedError('playSource() has not been implemented.');
  }

  /// Pauses playback for source [id].
  Future<void> pauseSource(String id) {
    throw UnimplementedError('pauseSource() has not been implemented.');
  }

  /// Stops playback for source [id] and resets its playhead.
  Future<void> stopSource(String id) {
    throw UnimplementedError('stopSource() has not been implemented.');
  }

  /// Updates the 3D position in meters of source [id].
  Future<void> setSourcePosition(String id, SpatialVector3 position) {
    throw UnimplementedError('setSourcePosition() has not been implemented.');
  }

  /// Updates the volume (`0.0..1.0`) of source [id].
  Future<void> setSourceVolume(String id, double volume) {
    throw UnimplementedError('setSourceVolume() has not been implemented.');
  }

  /// Updates the playback rate (`0.25..4.0`) of source [id].
  Future<void> setSourceRate(String id, double rate) {
    throw UnimplementedError('setSourceRate() has not been implemented.');
  }

  /// Updates the obstruction attenuation in dB (`-100.0..0.0`) of source [id].
  Future<void> setSourceObstruction(String id, double dB) {
    throw UnimplementedError(
      'setSourceObstruction() has not been implemented.',
    );
  }

  /// Updates the occlusion attenuation in dB (`-100.0..0.0`) of source [id].
  Future<void> setSourceOcclusion(String id, double dB) {
    throw UnimplementedError('setSourceOcclusion() has not been implemented.');
  }

  /// Updates the rendering algorithm of source [id].
  Future<void> setSourceRenderingAlgorithm(
    String id,
    SpatialRenderingAlgorithm algorithm,
  ) {
    throw UnimplementedError(
      'setSourceRenderingAlgorithm() has not been implemented.',
    );
  }

  /// Detaches and removes source [id] from the engine.
  Future<void> removeSource(String id) {
    throw UnimplementedError('removeSource() has not been implemented.');
  }

  /// Broadcast stream of native audio route, interruption, completion, and error events.
  Stream<SpatialAudioEvent> get eventStream {
    throw UnimplementedError('eventStream has not been implemented.');
  }
}
