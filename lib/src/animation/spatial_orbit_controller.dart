import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../models/spatial_vector3.dart';
import '../spatial_audio_source.dart';

/// Pure-Dart 3D circular path animator that moves a [SpatialAudioSource]
/// around the listener `(0, elevationMeters, 0)` on the horizontal XZ plane.
class SpatialOrbitController {
  /// Creates a [SpatialOrbitController] for [source].
  SpatialOrbitController({
    required this.source,
    this.radiusMeters = 2.0,
    this.elevationMeters = 0.0,
    this.revolutionsPerMinute = 6.0,
    this.clockwise = true,
    int updateRateHz = 30,
    double initialAngleRad = 0.0,
  }) : updateRateHz = updateRateHz.clamp(1, 120),
       _angleRad = initialAngleRad;

  /// Target audio source driven by this controller.
  final SpatialAudioSource source;

  /// Horizontal orbit radius in meters.
  double radiusMeters;

  /// Vertical Y elevation offset in meters.
  double elevationMeters;

  /// Angular speed in revolutions per minute (`RPM`).
  double revolutionsPerMinute;

  /// Whether the orbit moves clockwise when viewed from above (`+Y`).
  ///
  /// At `angleRad = 0`, the source starts directly in front (`-Z`):
  /// - Clockwise: Front (`-Z`) -> Right (`+X`) -> Back (`+Z`) -> Left (`-X`)
  /// - Counter-clockwise: Front (`-Z`) -> Left (`-X`) -> Back (`+Z`) -> Right (`+X`)
  bool clockwise;

  /// Timer update frequency in Hz (`1..120`).
  final int updateRateHz;

  Timer? _timer;
  DateTime? _lastTickAt;
  double _angleRad;
  bool _disposed = false;

  /// Whether the periodic orbit animation timer is currently active.
  bool get isRunning => _timer != null;

  /// Current orbit phase angle in radians (`0` = directly in front `-Z`).
  double get angleRad => _angleRad;

  /// Computes the 3D position on the orbit circle for [angleRad].
  SpatialVector3 positionAtAngle(double angleRad) {
    return SpatialVector3(
      radiusMeters * math.sin(angleRad),
      elevationMeters,
      -radiusMeters * math.cos(angleRad),
    );
  }

  /// Advances the orbit by [elapsed] and updates [source] position.
  Future<SpatialVector3> step(Duration elapsed) async {
    final dtSec = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if (dtSec > 0 && revolutionsPerMinute != 0) {
      final direction = clockwise ? 1.0 : -1.0;
      final radPerSec = (revolutionsPerMinute / 60.0) * 2.0 * math.pi;
      _angleRad = (_angleRad + direction * radPerSec * dtSec) % (2.0 * math.pi);
    }
    final nextPosition = positionAtAngle(_angleRad);
    if (!source.isRemoved) {
      await source.setPosition(nextPosition);
    }
    return nextPosition;
  }

  /// Starts driving [source] along the configured circular orbit.
  void start() {
    if (_disposed || _timer != null || source.isRemoved) {
      return;
    }
    _lastTickAt = DateTime.now();
    unawaited(_pushInitialPosition());

    final intervalUs = (Duration.microsecondsPerSecond / updateRateHz).round();
    _timer = Timer.periodic(Duration(microseconds: intervalUs), (_) {
      if (_disposed || source.isRemoved) {
        stop();
        return;
      }
      final now = DateTime.now();
      final prev = _lastTickAt ?? now;
      _lastTickAt = now;
      unawaited(_runGuarded(() => step(now.difference(prev))));
    });
  }

  Future<void> _pushInitialPosition() {
    return _runGuarded(() => source.setPosition(positionAtAngle(_angleRad)));
  }

  Future<void> _runGuarded(Future<void> Function() action) async {
    if (_disposed || source.isRemoved) {
      stop();
      return;
    }
    try {
      await action();
    } on StateError {
      stop();
    } on PlatformException {
      stop();
    }
  }

  /// Stops the orbit timer without disposing this controller.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastTickAt = null;
  }

  /// Stops the orbit timer and marks this controller as disposed.
  void dispose() {
    _disposed = true;
    stop();
  }
}
