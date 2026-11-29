/// Listener head orientation in degrees using the same sign conventions as
/// `airpods_motion_flutter`'s `HeadphoneMotionSample`:
/// - [pitchDeg]: `+` looking up, `-` looking down
/// - [rollDeg]: `+` tilting right, `-` tilting left
/// - [yawDeg]: `-` turning left, `+` turning right
class SpatialOrientation {
  /// Creates a [SpatialOrientation] with Euler angles in degrees.
  const SpatialOrientation({
    this.pitchDeg = 0.0,
    this.rollDeg = 0.0,
    this.yawDeg = 0.0,
  });

  /// Neutral forward-facing orientation `(0, 0, 0)`.
  static const SpatialOrientation zero = SpatialOrientation();

  /// Deserializes a [SpatialOrientation] from a key-value map.
  factory SpatialOrientation.fromMap(Map<String, dynamic> map) {
    return SpatialOrientation(
      pitchDeg: (map['pitchDeg'] as num?)?.toDouble() ?? 0.0,
      rollDeg: (map['rollDeg'] as num?)?.toDouble() ?? 0.0,
      yawDeg: (map['yawDeg'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Pitch angle in degrees (`+Up / -Down`).
  final double pitchDeg;

  /// Roll angle in degrees (`+Tilt Right / -Tilt Left`).
  final double rollDeg;

  /// Yaw angle in degrees (`-Left / +Right`).
  final double yawDeg;

  /// Returns a copy of this orientation with the specified fields updated.
  SpatialOrientation copyWith({
    double? pitchDeg,
    double? rollDeg,
    double? yawDeg,
  }) {
    return SpatialOrientation(
      pitchDeg: pitchDeg ?? this.pitchDeg,
      rollDeg: rollDeg ?? this.rollDeg,
      yawDeg: yawDeg ?? this.yawDeg,
    );
  }

  /// Serializes this orientation to a method-channel-compatible map.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'pitchDeg': pitchDeg,
    'rollDeg': rollDeg,
    'yawDeg': yawDeg,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialOrientation &&
          runtimeType == other.runtimeType &&
          pitchDeg == other.pitchDeg &&
          rollDeg == other.rollDeg &&
          yawDeg == other.yawDeg;

  @override
  int get hashCode => Object.hash(pitchDeg, rollDeg, yawDeg);

  @override
  String toString() =>
      'SpatialOrientation(pitchDeg: $pitchDeg, rollDeg: $rollDeg, yawDeg: $yawDeg)';
}
