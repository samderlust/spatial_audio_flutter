import 'package:flutter/foundation.dart';

import 'models/spatial_audio_config.dart';
import 'models/spatial_vector3.dart';
import 'spatial_audio_platform_interface.dart';

/// Handle to a loaded audio source managed by [SpatialAudioEngine].
class SpatialAudioSource {
  /// Creates a [SpatialAudioSource] bound to [platform] and [id].
  SpatialAudioSource({
    required this.id,
    required SpatialAudioPlatform platform,
    SpatialVector3 initialPosition = SpatialVector3.zero,
    void Function(String id)? onRemoved,
  }) : _platform = platform,
       _position = initialPosition,
       _onRemoved = onRemoved;

  /// Unique identifier of this source within the engine.
  final String id;

  final SpatialAudioPlatform _platform;
  final void Function(String id)? _onRemoved;

  SpatialVector3 _position;
  bool _isRemoved = false;

  /// Last 3D position assigned to this source in meters.
  SpatialVector3 get position => _position;

  /// Whether this source has been removed from the engine.
  bool get isRemoved => _isRemoved;

  /// Marks this source handle as removed without invoking platform teardown.
  @internal
  void markRemoved() {
    _isRemoved = true;
  }

  /// Starts or resumes playback of this source.
  ///
  /// When [loop] is provided, updates whether playback loops gaplessly.
  Future<void> play({bool? loop}) async {
    _ensureNotRemoved();
    await _platform.playSource(id, loop: loop);
  }

  /// Pauses playback of this source, preserving its current playhead position.
  Future<void> pause() async {
    _ensureNotRemoved();
    await _platform.pauseSource(id);
  }

  /// Stops playback of this source and resets its playhead.
  Future<void> stop() async {
    _ensureNotRemoved();
    await _platform.stopSource(id);
  }

  /// Updates the 3D position of this source in right-handed meters.
  Future<void> setPosition(SpatialVector3 position) async {
    _ensureNotRemoved();
    _position = position;
    await _platform.setSourcePosition(id, position);
  }

  /// Sets source gain in `0.0..1.0`.
  Future<void> setVolume(double volume) async {
    _ensureNotRemoved();
    await _platform.setSourceVolume(id, volume.clamp(0.0, 1.0));
  }

  /// Sets playback speed multiplier in `0.25..4.0`.
  Future<void> setRate(double rate) async {
    _ensureNotRemoved();
    await _platform.setSourceRate(id, rate.clamp(0.25, 4.0));
  }

  /// Sets direct-path obstruction attenuation in dB (`-100.0..0.0`).
  Future<void> setObstruction(double dB) async {
    _ensureNotRemoved();
    await _platform.setSourceObstruction(id, dB.clamp(-100.0, 0.0));
  }

  /// Sets full-path occlusion attenuation in dB (`-100.0..0.0`).
  Future<void> setOcclusion(double dB) async {
    _ensureNotRemoved();
    await _platform.setSourceOcclusion(id, dB.clamp(-100.0, 0.0));
  }

  /// Sets the spatial rendering algorithm for this source.
  Future<void> setRenderingAlgorithm(
    SpatialRenderingAlgorithm algorithm,
  ) async {
    _ensureNotRemoved();
    await _platform.setSourceRenderingAlgorithm(id, algorithm);
  }

  /// Detaches and removes this source from the native audio engine.
  Future<void> remove() async {
    if (_isRemoved) {
      return;
    }
    _isRemoved = true;
    _onRemoved?.call(id);
    await _platform.removeSource(id);
  }

  void _ensureNotRemoved() {
    if (_isRemoved) {
      throw StateError('SpatialAudioSource "$id" has already been removed.');
    }
  }
}
