import 'dart:math' as math;

/// A 3D position or direction vector in right-handed meter coordinates.
///
/// Matches Apple's `AVAudio3DPoint` and `airpods_motion_flutter` axes:
/// - `+X`: right
/// - `+Y`: up
/// - `-Z`: forward
class SpatialVector3 {
  /// Creates a 3D vector with positional [x], [y], and [z] components in meters.
  const SpatialVector3(this.x, this.y, this.z);

  /// Origin vector `(0, 0, 0)`.
  static const SpatialVector3 zero = SpatialVector3(0.0, 0.0, 0.0);

  /// Deserializes a [SpatialVector3] from a key-value map.
  factory SpatialVector3.fromMap(Map<String, dynamic> map) {
    return SpatialVector3(
      (map['x'] as num?)?.toDouble() ?? 0.0,
      (map['y'] as num?)?.toDouble() ?? 0.0,
      (map['z'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// X-axis coordinate in meters (`+` right, `-` left).
  final double x;

  /// Y-axis coordinate in meters (`+` up, `-` down).
  final double y;

  /// Z-axis coordinate in meters (`-` forward, `+` behind).
  final double z;

  /// Euclidean length of this vector (`sqrt(x^2 + y^2 + z^2)`).
  double get magnitude => math.sqrt(x * x + y * y + z * z);

  /// Returns the Euclidean distance in meters between `this` and [other].
  double distanceTo(SpatialVector3 other) {
    final dx = x - other.x;
    final dy = y - other.y;
    final dz = z - other.z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  /// Returns a unit-length vector pointing in the same direction, or [zero]
  /// when [magnitude] is near zero.
  SpatialVector3 get normalized {
    final len = magnitude;
    if (len <= 1e-12) {
      return SpatialVector3.zero;
    }
    return SpatialVector3(x / len, y / len, z / len);
  }

  /// Component-wise addition.
  SpatialVector3 operator +(SpatialVector3 other) =>
      SpatialVector3(x + other.x, y + other.y, z + other.z);

  /// Component-wise subtraction.
  SpatialVector3 operator -(SpatialVector3 other) =>
      SpatialVector3(x - other.x, y - other.y, z - other.z);

  /// Uniform scalar multiplication.
  SpatialVector3 operator *(double scalar) =>
      SpatialVector3(x * scalar, y * scalar, z * scalar);

  /// Serializes this vector to a method-channel-compatible map.
  Map<String, dynamic> toMap() => <String, dynamic>{'x': x, 'y': y, 'z': z};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpatialVector3 &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y &&
          z == other.z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => 'SpatialVector3(x: $x, y: $y, z: $z)';
}
