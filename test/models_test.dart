import 'package:flutter_test/flutter_test.dart';
import 'package:spatial_audio_flutter/spatial_audio_flutter.dart';

void main() {
  group('SpatialVector3', () {
    test(
      'supports arithmetic, distance, magnitude, normalization, and map',
      () {
        const a = SpatialVector3(3.0, 4.0, 0.0);
        const b = SpatialVector3(0.0, 0.0, 0.0);

        expect(SpatialVector3.zero, equals(b));
        expect(a.magnitude, closeTo(5.0, 1e-9));
        expect(a.distanceTo(b), closeTo(5.0, 1e-9));
        expect(a.normalized, equals(const SpatialVector3(0.6, 0.8, 0.0)));
        expect(SpatialVector3.zero.normalized, equals(SpatialVector3.zero));
        expect(
          a + const SpatialVector3(1.0, -1.0, 2.0),
          const SpatialVector3(4.0, 3.0, 2.0),
        );
        expect(
          a - const SpatialVector3(1.0, 2.0, 3.0),
          const SpatialVector3(2.0, 2.0, -3.0),
        );
        expect(a * 2.0, const SpatialVector3(6.0, 8.0, 0.0));

        final roundTrip = SpatialVector3.fromMap(a.toMap());
        expect(roundTrip, equals(a));
        expect(roundTrip.hashCode, equals(a.hashCode));
      },
    );
  });

  group('SpatialOrientation', () {
    test('serializes and copies Euler orientation angles', () {
      const ori = SpatialOrientation(
        pitchDeg: 10.0,
        rollDeg: -5.0,
        yawDeg: 45.0,
      );
      expect(SpatialOrientation.zero, equals(const SpatialOrientation()));
      expect(
        ori.copyWith(yawDeg: -30.0),
        equals(
          const SpatialOrientation(
            pitchDeg: 10.0,
            rollDeg: -5.0,
            yawDeg: -30.0,
          ),
        ),
      );
      final roundTrip = SpatialOrientation.fromMap(ori.toMap());
      expect(roundTrip, equals(ori));
      expect(roundTrip.hashCode, equals(ori.hashCode));
    });
  });

  group('SpatialAudioConfig & enums', () {
    test('wireValue round-trips all enums with safe defaults', () {
      for (final alg in SpatialRenderingAlgorithm.values) {
        expect(SpatialRenderingAlgorithm.fromWireValue(alg.wireValue), alg);
      }
      expect(
        SpatialRenderingAlgorithm.fromWireValue('invalid'),
        SpatialRenderingAlgorithm.hrtfHQ,
      );

      for (final model in SpatialDistanceModel.values) {
        expect(SpatialDistanceModel.fromWireValue(model.wireValue), model);
      }
      expect(
        SpatialDistanceModel.fromWireValue('invalid'),
        SpatialDistanceModel.inverse,
      );

      for (final preset in SpatialReverbPreset.values) {
        expect(SpatialReverbPreset.fromWireValue(preset.wireValue), preset);
      }
      expect(
        SpatialReverbPreset.fromWireValue('invalid'),
        SpatialReverbPreset.mediumRoom,
      );
    });

    test('SpatialAudioConfig, attenuation, and reverb round-trip', () {
      const config = SpatialAudioConfig(
        defaultRenderingAlgorithm: SpatialRenderingAlgorithm.sphericalHead,
        distanceAttenuation: SpatialDistanceAttenuation(
          model: SpatialDistanceModel.linear,
          referenceDistance: 2.0,
          maximumDistance: 50.0,
          rolloffFactor: 1.5,
        ),
        reverb: SpatialReverbConfig(
          enabled: true,
          preset: SpatialReverbPreset.cathedral,
          levelPercent: 150.0,
        ),
        mixWithOthers: false,
      );

      expect(config.reverb.toMap()['levelPercent'], 100.0);
      final decoded = SpatialAudioConfig.fromMap(config.toMap());
      expect(
        decoded.defaultRenderingAlgorithm,
        SpatialRenderingAlgorithm.sphericalHead,
      );
      expect(decoded.distanceAttenuation, config.distanceAttenuation);
      expect(decoded.reverb.enabled, isTrue);
      expect(decoded.reverb.preset, SpatialReverbPreset.cathedral);
      expect(decoded.reverb.levelPercent, 100.0);
      expect(decoded.mixWithOthers, isFalse);

      final copied = config.copyWith(mixWithOthers: true);
      expect(copied.mixWithOthers, isTrue);
    });
  });

  group('SpatialAudioCapabilities', () {
    test('round-trips capability maps and unsupported default', () {
      expect(SpatialAudioCapabilities.unsupported.isSupported, isFalse);
      const caps = SpatialAudioCapabilities(
        isSupported: true,
        isSpatialAudioEnabled: true,
        routeName: 'AirPods Pro',
        isHeadphonesConnected: true,
      );
      final decoded = SpatialAudioCapabilities.fromMap(caps.toMap());
      expect(decoded, equals(caps));
      expect(decoded.hashCode, equals(caps.hashCode));
      expect(
        caps.copyWith(routeName: 'Built-in Output').routeName,
        'Built-in Output',
      );
    });
  });

  group('SpatialAudioEvent', () {
    test('deserializes all sealed event subtypes', () {
      final routeEvent = SpatialAudioEvent.fromMap(<String, dynamic>{
        'type': 'routeChanged',
        'capabilities': <String, dynamic>{
          'isSupported': true,
          'isSpatialAudioEnabled': true,
          'routeName': 'AirPods Max',
          'isHeadphonesConnected': true,
        },
      });
      expect(routeEvent, isA<SpatialRouteChangedEvent>());
      expect(routeEvent.type, SpatialAudioEventType.routeChanged);
      expect(
        (routeEvent as SpatialRouteChangedEvent).capabilities.routeName,
        'AirPods Max',
      );

      final intBegan = SpatialAudioEvent.fromMap(<String, dynamic>{
        'type': 'interruptionBegan',
      });
      expect(intBegan, const SpatialInterruptionBeganEvent());
      expect(intBegan.type, SpatialAudioEventType.interruptionBegan);

      final intEnded = SpatialAudioEvent.fromMap(<String, dynamic>{
        'type': 'interruptionEnded',
        'shouldResume': true,
      });
      expect(intEnded, const SpatialInterruptionEndedEvent(shouldResume: true));
      expect(intEnded.type, SpatialAudioEventType.interruptionEnded);

      final completed = SpatialAudioEvent.fromMap(<String, dynamic>{
        'type': 'sourceCompleted',
        'sourceId': 'chime_1',
      });
      expect(completed, const SpatialSourceCompletedEvent(sourceId: 'chime_1'));
      expect(completed.type, SpatialAudioEventType.sourceCompleted);

      final error = SpatialAudioEvent.fromMap(<String, dynamic>{
        'type': 'error',
        'code': 'DECODE_ERR',
        'message': 'Bad WAV header',
      });
      expect(
        error,
        const SpatialAudioErrorEvent(
          code: 'DECODE_ERR',
          message: 'Bad WAV header',
        ),
      );
      expect(error.type, SpatialAudioEventType.error);
    });
  });
}
