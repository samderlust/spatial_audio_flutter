/// Spatial rendering algorithm mapped to Apple's `AVAudio3DMixingRenderingAlgorithm`.
enum SpatialRenderingAlgorithm {
  /// Automatically picks the best spatializer for the active output route.
  auto('auto'),

  /// Highest-quality Head-Related Transfer Function rendering (`HRTFHQ`).
  hrtfHQ('hrtfHQ'),

  /// Standard Head-Related Transfer Function rendering (`HRTF`).
  hrtf('hrtf'),

  /// Lightweight spherical head model rendering.
  sphericalHead('sphericalHead'),

  /// Simple stereo equal-power panning.
  equalPowerPanning('equalPowerPanning'),

  /// Bypasses 3D spatialization and passes stereo audio directly through.
  stereoPassThrough('stereoPassThrough');

  const SpatialRenderingAlgorithm(this.wireValue);

  /// Wire string sent over the MethodChannel.
  final String wireValue;

  /// Parses a [SpatialRenderingAlgorithm] from its wire string.
  static SpatialRenderingAlgorithm fromWireValue(String? value) {
    for (final item in values) {
      if (item.wireValue == value) {
        return item;
      }
    }
    return SpatialRenderingAlgorithm.hrtfHQ;
  }
}

/// Distance attenuation curve mapped to `AVAudioEnvironmentDistanceAttenuationModel`.
enum SpatialDistanceModel {
  /// Inverse distance rolloff (`1 / distance`).
  inverse('inverse'),

  /// Linear distance rolloff between reference and maximum distance.
  linear('linear'),

  /// Exponential distance rolloff.
  exponential('exponential');

  const SpatialDistanceModel(this.wireValue);

  /// Wire string sent over the MethodChannel.
  final String wireValue;

  /// Parses a [SpatialDistanceModel] from its wire string.
  static SpatialDistanceModel fromWireValue(String? value) {
    for (final item in values) {
      if (item.wireValue == value) {
        return item;
      }
    }
    return SpatialDistanceModel.inverse;
  }
}

/// Distance attenuation parameters for `AVAudioEnvironmentNode.distanceAttenuationParameters`.
class SpatialDistanceAttenuation {
  /// Creates a [SpatialDistanceAttenuation] configuration.
  const SpatialDistanceAttenuation({
    this.model = SpatialDistanceModel.inverse,
    this.referenceDistance = 1.0,
    this.maximumDistance = 100.0,
    this.rolloffFactor = 1.0,
  });

  /// Deserializes a [SpatialDistanceAttenuation] from a key-value map.
  factory SpatialDistanceAttenuation.fromMap(Map<String, dynamic> map) {
    return SpatialDistanceAttenuation(
      model: SpatialDistanceModel.fromWireValue(map['model'] as String?),
      referenceDistance: (map['referenceDistance'] as num?)?.toDouble() ?? 1.0,
      maximumDistance: (map['maximumDistance'] as num?)?.toDouble() ?? 100.0,
      rolloffFactor: (map['rolloffFactor'] as num?)?.toDouble() ?? 1.0,
    );
  }

  /// Distance rolloff curve model.
  final SpatialDistanceModel model;

  /// Distance in meters at which attenuation begins.
  final double referenceDistance;

  /// Distance in meters beyond which attenuation stops increasing.
  final double maximumDistance;

  /// Attenuation curve steepness multiplier.
  final double rolloffFactor;

  /// Returns a copy of this configuration with updated fields.
  SpatialDistanceAttenuation copyWith({
    SpatialDistanceModel? model,
    double? referenceDistance,
    double? maximumDistance,
    double? rolloffFactor,
  }) {
    return SpatialDistanceAttenuation(
      model: model ?? this.model,
      referenceDistance: referenceDistance ?? this.referenceDistance,
      maximumDistance: maximumDistance ?? this.maximumDistance,
      rolloffFactor: rolloffFactor ?? this.rolloffFactor,
    );
  }

  /// Serializes this configuration to a method-channel-compatible map.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'model': model.wireValue,
    'referenceDistance': referenceDistance,
    'maximumDistance': maximumDistance,
    'rolloffFactor': rolloffFactor,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialDistanceAttenuation &&
          runtimeType == other.runtimeType &&
          model == other.model &&
          referenceDistance == other.referenceDistance &&
          maximumDistance == other.maximumDistance &&
          rolloffFactor == other.rolloffFactor;

  @override
  int get hashCode =>
      Object.hash(model, referenceDistance, maximumDistance, rolloffFactor);

  @override
  String toString() =>
      'SpatialDistanceAttenuation(model: $model, referenceDistance: $referenceDistance, '
      'maximumDistance: $maximumDistance, rolloffFactor: $rolloffFactor)';
}

/// Environmental reverb preset mapped to `AVAudioUnitReverbPreset`.
enum SpatialReverbPreset {
  /// Disables reverb processing.
  none('none'),

  /// Small studio / living room.
  smallRoom('smallRoom'),

  /// Medium acoustic room.
  mediumRoom('mediumRoom'),

  /// Large acoustic room.
  largeRoom('largeRoom'),

  /// Medium concert hall.
  mediumHall('mediumHall'),

  /// Large concert hall.
  largeHall('largeHall'),

  /// Reverberant cathedral space.
  cathedral('cathedral'),

  /// Classic studio plate reverb.
  plate('plate'),

  /// Medium acoustic chamber.
  mediumChamber('mediumChamber'),

  /// Large acoustic chamber.
  largeChamber('largeChamber');

  const SpatialReverbPreset(this.wireValue);

  /// Wire string sent over the MethodChannel.
  final String wireValue;

  /// Parses a [SpatialReverbPreset] from its wire string.
  static SpatialReverbPreset fromWireValue(String? value) {
    for (final item in values) {
      if (item.wireValue == value) {
        return item;
      }
    }
    return SpatialReverbPreset.mediumRoom;
  }
}

/// Reverb configuration for `AVAudioEnvironmentNode.reverbParameters`.
class SpatialReverbConfig {
  /// Creates a [SpatialReverbConfig].
  const SpatialReverbConfig({
    this.enabled = false,
    this.preset = SpatialReverbPreset.mediumRoom,
    this.levelPercent = 20.0,
  });

  /// Deserializes a [SpatialReverbConfig] from a key-value map.
  factory SpatialReverbConfig.fromMap(Map<String, dynamic> map) {
    return SpatialReverbConfig(
      enabled: (map['enabled'] as bool?) ?? false,
      preset: SpatialReverbPreset.fromWireValue(map['preset'] as String?),
      levelPercent: (map['levelPercent'] as num?)?.toDouble() ?? 20.0,
    );
  }

  /// Whether environmental reverb is enabled.
  final bool enabled;

  /// Acoustic room preset.
  final SpatialReverbPreset preset;

  /// Wet/dry reverb blend level percentage (`0.0..100.0`).
  final double levelPercent;

  /// Returns a copy of this configuration with updated fields.
  SpatialReverbConfig copyWith({
    bool? enabled,
    SpatialReverbPreset? preset,
    double? levelPercent,
  }) {
    return SpatialReverbConfig(
      enabled: enabled ?? this.enabled,
      preset: preset ?? this.preset,
      levelPercent: levelPercent ?? this.levelPercent,
    );
  }

  /// Serializes this configuration to a method-channel-compatible map.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'enabled': enabled,
    'preset': preset.wireValue,
    'levelPercent': levelPercent.clamp(0.0, 100.0),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialReverbConfig &&
          runtimeType == other.runtimeType &&
          enabled == other.enabled &&
          preset == other.preset &&
          levelPercent == other.levelPercent;

  @override
  int get hashCode => Object.hash(enabled, preset, levelPercent);

  @override
  String toString() =>
      'SpatialReverbConfig(enabled: $enabled, preset: $preset, levelPercent: $levelPercent)';
}

/// Top-level initialization configuration for `SpatialAudioEngine`.
class SpatialAudioConfig {
  /// Creates a [SpatialAudioConfig].
  const SpatialAudioConfig({
    this.defaultRenderingAlgorithm = SpatialRenderingAlgorithm.hrtfHQ,
    this.distanceAttenuation = const SpatialDistanceAttenuation(),
    this.reverb = const SpatialReverbConfig(),
    this.mixWithOthers = true,
  });

  /// Deserializes a [SpatialAudioConfig] from a key-value map.
  factory SpatialAudioConfig.fromMap(Map<String, dynamic> map) {
    final attenuationMap = map['distanceAttenuation'];
    final reverbMap = map['reverb'];
    return SpatialAudioConfig(
      defaultRenderingAlgorithm: SpatialRenderingAlgorithm.fromWireValue(
        map['defaultRenderingAlgorithm'] as String?,
      ),
      distanceAttenuation:
          attenuationMap is Map
              ? SpatialDistanceAttenuation.fromMap(
                Map<String, dynamic>.from(attenuationMap),
              )
              : const SpatialDistanceAttenuation(),
      reverb:
          reverbMap is Map
              ? SpatialReverbConfig.fromMap(
                Map<String, dynamic>.from(reverbMap),
              )
              : const SpatialReverbConfig(),
      mixWithOthers: (map['mixWithOthers'] as bool?) ?? true,
    );
  }

  /// Default spatial rendering algorithm applied to newly loaded spatial sources.
  final SpatialRenderingAlgorithm defaultRenderingAlgorithm;

  /// Environment distance attenuation curve and bounds.
  final SpatialDistanceAttenuation distanceAttenuation;

  /// Environment reverb configuration.
  final SpatialReverbConfig reverb;

  /// On iOS, sets `AVAudioSessionCategoryOptions.mixWithOthers` so spatial
  /// audio can coexist with background music or other apps.
  final bool mixWithOthers;

  /// Returns a copy of this configuration with updated fields.
  SpatialAudioConfig copyWith({
    SpatialRenderingAlgorithm? defaultRenderingAlgorithm,
    SpatialDistanceAttenuation? distanceAttenuation,
    SpatialReverbConfig? reverb,
    bool? mixWithOthers,
  }) {
    return SpatialAudioConfig(
      defaultRenderingAlgorithm:
          defaultRenderingAlgorithm ?? this.defaultRenderingAlgorithm,
      distanceAttenuation: distanceAttenuation ?? this.distanceAttenuation,
      reverb: reverb ?? this.reverb,
      mixWithOthers: mixWithOthers ?? this.mixWithOthers,
    );
  }

  /// Serializes this configuration to a method-channel-compatible map.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'defaultRenderingAlgorithm': defaultRenderingAlgorithm.wireValue,
    'distanceAttenuation': distanceAttenuation.toMap(),
    'reverb': reverb.toMap(),
    'mixWithOthers': mixWithOthers,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialAudioConfig &&
          runtimeType == other.runtimeType &&
          defaultRenderingAlgorithm == other.defaultRenderingAlgorithm &&
          distanceAttenuation == other.distanceAttenuation &&
          reverb == other.reverb &&
          mixWithOthers == other.mixWithOthers;

  @override
  int get hashCode => Object.hash(
    defaultRenderingAlgorithm,
    distanceAttenuation,
    reverb,
    mixWithOthers,
  );

  @override
  String toString() =>
      'SpatialAudioConfig(defaultRenderingAlgorithm: $defaultRenderingAlgorithm, '
      'distanceAttenuation: $distanceAttenuation, reverb: $reverb, '
      'mixWithOthers: $mixWithOthers)';
}
