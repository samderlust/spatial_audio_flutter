import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spatial_audio_flutter/spatial_audio_flutter.dart';

class _RecordingPlatform extends SpatialAudioPlatform {
  final List<SpatialVector3> recordedPositions = <SpatialVector3>[];
  Object? nextSetPositionError;

  @override
  Future<void> setSourcePosition(String id, SpatialVector3 position) async {
    final error = nextSetPositionError;
    if (error != null) {
      throw error;
    }
    recordedPositions.add(position);
  }

  @override
  Future<void> removeSource(String id) async {}
}

void main() {
  group('SpatialOrbitController', () {
    test(
      'positionAtAngle places source at Front, Right, Back, Left in right-handed space',
      () {
        final platform = _RecordingPlatform();
        final source = SpatialAudioSource(id: 'orbiter', platform: platform);
        final orbit = SpatialOrbitController(
          source: source,
          radiusMeters: 2.5,
          elevationMeters: 0.75,
        );

        final front = orbit.positionAtAngle(0.0);
        expect(front.x, closeTo(0.0, 1e-9));
        expect(front.y, closeTo(0.75, 1e-9));
        expect(front.z, closeTo(-2.5, 1e-9));

        final right = orbit.positionAtAngle(math.pi / 2.0);
        expect(right.x, closeTo(2.5, 1e-9));
        expect(right.z, closeTo(0.0, 1e-9));

        final back = orbit.positionAtAngle(math.pi);
        expect(back.x, closeTo(0.0, 1e-9));
        expect(back.z, closeTo(2.5, 1e-9));

        final left = orbit.positionAtAngle(3.0 * math.pi / 2.0);
        expect(left.x, closeTo(-2.5, 1e-9));
        expect(left.z, closeTo(0.0, 1e-9));
      },
    );

    test(
      'step advances clockwise and counter-clockwise around the listener',
      () async {
        final platform = _RecordingPlatform();
        final source = SpatialAudioSource(id: 'orbiter', platform: platform);
        final cwOrbit = SpatialOrbitController(
          source: source,
          radiusMeters: 2.0,
          revolutionsPerMinute: 60.0, // 1 rev/sec -> 90 deg in 250ms
          clockwise: true,
        );

        final quarterTurnPos = await cwOrbit.step(
          const Duration(milliseconds: 250),
        );
        expect(quarterTurnPos.x, closeTo(2.0, 1e-6)); // Right (+X)
        expect(quarterTurnPos.z, closeTo(0.0, 1e-6));
        expect(source.position, equals(quarterTurnPos));
        expect(platform.recordedPositions, hasLength(1));

        final ccwOrbit = SpatialOrbitController(
          source: source,
          radiusMeters: 2.0,
          revolutionsPerMinute: 60.0,
          clockwise: false,
        );
        final ccwQuarter = await ccwOrbit.step(
          const Duration(milliseconds: 250),
        );
        expect(ccwQuarter.x, closeTo(-2.0, 1e-6)); // Left (-X)
        expect(ccwQuarter.z, closeTo(0.0, 1e-6));
      },
    );

    test(
      'start/stop/dispose manage periodic updates and stop when source removed',
      () async {
        final platform = _RecordingPlatform();
        final source = SpatialAudioSource(id: 'orbiter', platform: platform);
        final orbit = SpatialOrbitController(
          source: source,
          radiusMeters: 1.5,
          revolutionsPerMinute: 30.0,
          updateRateHz: 50,
        );

        expect(orbit.isRunning, isFalse);
        orbit.start();
        expect(orbit.isRunning, isTrue);

        await Future<void>.delayed(const Duration(milliseconds: 70));
        expect(platform.recordedPositions.length, greaterThanOrEqualTo(2));

        orbit.stop();
        expect(orbit.isRunning, isFalse);
        final countAfterStop = platform.recordedPositions.length;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(platform.recordedPositions.length, countAfterStop);

        orbit.start();
        await source.remove();
        await Future<void>.delayed(const Duration(milliseconds: 35));
        expect(orbit.isRunning, isFalse);

        orbit.dispose();
        orbit.start(); // Remains stopped after dispose().
        expect(orbit.isRunning, isFalse);
      },
    );

    test(
      'start() and periodic ticks swallow StateError and PlatformException without leaking async errors',
      () async {
        final uncaughtErrors = <Object>[];

        await runZonedGuarded(
          () async {
            final platform = _RecordingPlatform();
            final source = SpatialAudioSource(
              id: 'orbiter',
              platform: platform,
            );
            final orbit = SpatialOrbitController(
              source: source,
              updateRateHz: 60,
            );

            // PlatformException during initial position push stops the timer cleanly.
            platform.nextSetPositionError = PlatformException(
              code: 'SOURCE_NOT_FOUND',
              message: 'missing',
            );
            orbit.start();
            await Future<void>.delayed(const Duration(milliseconds: 30));
            expect(orbit.isRunning, isFalse);

            // PlatformException during a subsequent periodic tick stops the timer cleanly.
            platform.nextSetPositionError = null;
            orbit.start();
            expect(orbit.isRunning, isTrue);
            await Future<void>.delayed(const Duration(milliseconds: 25));
            platform.nextSetPositionError = PlatformException(
              code: 'SOURCE_NOT_FOUND',
              message: 'removed natively',
            );
            await Future<void>.delayed(const Duration(milliseconds: 35));
            expect(orbit.isRunning, isFalse);

            // StateError during initial/tick push stops the timer cleanly.
            platform.nextSetPositionError = StateError('removed concurrently');
            orbit.start();
            await Future<void>.delayed(const Duration(milliseconds: 30));
            expect(orbit.isRunning, isFalse);

            orbit.dispose();
          },
          (error, _) {
            uncaughtErrors.add(error);
          },
        );

        expect(uncaughtErrors, isEmpty);
      },
    );
  });
}
