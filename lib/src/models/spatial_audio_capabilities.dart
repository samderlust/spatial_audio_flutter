/// Snapshot of the active device audio output route and spatial audio support.
class SpatialAudioCapabilities {
  /// Creates a [SpatialAudioCapabilities] snapshot.
  const SpatialAudioCapabilities({
    this.isSupported = false,
    this.isSpatialAudioEnabled = false,
    this.routeName = 'Unknown',
    this.isHeadphonesConnected = false,
  });

  /// Default snapshot returned when native spatial audio is unavailable.
  static const SpatialAudioCapabilities unsupported =
      SpatialAudioCapabilities();

  /// Deserializes a [SpatialAudioCapabilities] from a key-value map.
  factory SpatialAudioCapabilities.fromMap(Map<String, dynamic> map) {
    return SpatialAudioCapabilities(
      isSupported: (map['isSupported'] as bool?) ?? false,
      isSpatialAudioEnabled: (map['isSpatialAudioEnabled'] as bool?) ?? false,
      routeName: (map['routeName'] as String?) ?? 'Unknown',
      isHeadphonesConnected: (map['isHeadphonesConnected'] as bool?) ?? false,
    );
  }

  /// Whether native `AVAudioEngine` spatial audio is supported on this platform.
  final bool isSupported;

  /// Whether Personalized/Spatial Audio is active on the current output route.
  final bool isSpatialAudioEnabled;

  /// Human-readable name of the active audio output route (e.g. `AirPods Pro`).
  final String routeName;

  /// Whether wired or Bluetooth headphones are currently connected as output.
  final bool isHeadphonesConnected;

  /// Returns a copy of this snapshot with updated fields.
  SpatialAudioCapabilities copyWith({
    bool? isSupported,
    bool? isSpatialAudioEnabled,
    String? routeName,
    bool? isHeadphonesConnected,
  }) {
    return SpatialAudioCapabilities(
      isSupported: isSupported ?? this.isSupported,
      isSpatialAudioEnabled:
          isSpatialAudioEnabled ?? this.isSpatialAudioEnabled,
      routeName: routeName ?? this.routeName,
      isHeadphonesConnected:
          isHeadphonesConnected ?? this.isHeadphonesConnected,
    );
  }

  /// Serializes this snapshot to a map.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'isSupported': isSupported,
    'isSpatialAudioEnabled': isSpatialAudioEnabled,
    'routeName': routeName,
    'isHeadphonesConnected': isHeadphonesConnected,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialAudioCapabilities &&
          runtimeType == other.runtimeType &&
          isSupported == other.isSupported &&
          isSpatialAudioEnabled == other.isSpatialAudioEnabled &&
          routeName == other.routeName &&
          isHeadphonesConnected == other.isHeadphonesConnected;

  @override
  int get hashCode => Object.hash(
    isSupported,
    isSpatialAudioEnabled,
    routeName,
    isHeadphonesConnected,
  );

  @override
  String toString() =>
      'SpatialAudioCapabilities(isSupported: $isSupported, '
      'isSpatialAudioEnabled: $isSpatialAudioEnabled, routeName: $routeName, '
      'isHeadphonesConnected: $isHeadphonesConnected)';
}
