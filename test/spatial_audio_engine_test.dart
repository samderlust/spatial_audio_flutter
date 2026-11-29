import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spatial_audio_flutter/spatial_audio_flutter.dart';

class _TestAssetBundle extends CachingAssetBundle {
  _TestAssetBundle(this.assets);

  final Map<String, Uint8List> assets;

  @override
  Future<ByteData> load(String key) async {
    final bytes = assets[key];
    if (bytes == null) {
      throw StateError('Asset not found: $key');
    }
    return ByteData.sublistView(bytes);
  }
}

class _TrackingFakePlatform extends SpatialAudioPlatform {
  final StreamController<SpatialAudioEvent> _eventController =
      StreamController<SpatialAudioEvent>.broadcast();

  int eventStreamAccessCount = 0;

  bool get hasListener => _eventController.hasListener;

  @override
  Stream<SpatialAudioEvent> get eventStream {
    eventStreamAccessCount++;
    return _eventController.stream;
  }

  @override
  Future<bool> initialize({
    SpatialAudioConfig config = const SpatialAudioConfig(),
  }) async => true;

  @override
  Future<bool> start() async => true;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  Future<void> close() => _eventController.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const controlChannel = MethodChannel(
    MethodChannelSpatialAudio.methodChannelName,
  );
  const eventChannelMethod = MethodChannel(
    MethodChannelSpatialAudio.eventChannelName,
  );
  const codec = StandardMethodCodec();

  late List<MethodCall> recordedCalls;
  late int nextSourceCounter;

  setUp(() {
    recordedCalls = <MethodCall>[];
    nextSourceCounter = 0;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controlChannel, (MethodCall call) async {
          recordedCalls.add(call);
          switch (call.method) {
            case 'initialize':
            case 'start':
              return true;
            case 'getCapabilities':
              return <String, dynamic>{
                'isSupported': true,
                'isSpatialAudioEnabled': true,
                'routeName': 'AirPods Pro 2',
                'isHeadphonesConnected': true,
              };
            case 'loadFile':
            case 'loadBytes':
              final args = Map<String, dynamic>.from(call.arguments as Map);
              final requestedId = args['id'] as String?;
              if (requestedId != null && requestedId.isNotEmpty) {
                return requestedId;
              }
              nextSourceCounter++;
              return 'native_src_$nextSourceCounter';
            default:
              return null;
          }
        });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(eventChannelMethod, (MethodCall call) async {
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controlChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(eventChannelMethod, null);
  });

  Future<void> pushNativeEvent(Map<String, dynamic> event) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          MethodChannelSpatialAudio.eventChannelName,
          codec.encodeSuccessEnvelope(event),
          (_) {},
        );
  }

  group('SpatialAudioEngine & MethodChannelSpatialAudio', () {
    test(
      'initialize, start, stop, capabilities, and listener/environment setters',
      () async {
        final engine = SpatialAudioEngine(
          platform: MethodChannelSpatialAudio(),
        );
        addTearDown(engine.dispose);

        const config = SpatialAudioConfig(
          defaultRenderingAlgorithm: SpatialRenderingAlgorithm.hrtfHQ,
          reverb: SpatialReverbConfig(
            enabled: true,
            preset: SpatialReverbPreset.cathedral,
            levelPercent: 35.0,
          ),
          mixWithOthers: false,
        );

        expect(await engine.initialize(config: config), isTrue);
        expect(await engine.start(), isTrue);

        final caps = await engine.getCapabilities();
        expect(caps.isSupported, isTrue);
        expect(caps.isSpatialAudioEnabled, isTrue);
        expect(caps.routeName, 'AirPods Pro 2');
        expect(caps.isHeadphonesConnected, isTrue);

        await engine.setListenerPosition(const SpatialVector3(1.0, 0.5, -2.0));
        await engine.setListenerOrientation(
          pitchDeg: 12.0,
          rollDeg: -4.0,
          yawDeg: 33.0,
        );
        await engine.setReverb(
          const SpatialReverbConfig(
            enabled: true,
            preset: SpatialReverbPreset.largeHall,
            levelPercent: 40.0,
          ),
        );
        await engine.setDistanceAttenuation(
          const SpatialDistanceAttenuation(
            model: SpatialDistanceModel.exponential,
            referenceDistance: 1.5,
            maximumDistance: 40.0,
            rolloffFactor: 2.0,
          ),
        );
        await engine.stop();

        expect(
          recordedCalls.map((c) => c.method),
          containsAllInOrder(<String>[
            'initialize',
            'start',
            'getCapabilities',
            'setListenerPosition',
            'setListenerOrientation',
            'setReverb',
            'setDistanceAttenuation',
            'stop',
          ]),
        );

        final orientationCall = recordedCalls.firstWhere(
          (c) => c.method == 'setListenerOrientation',
        );
        expect(orientationCall.arguments, <String, dynamic>{
          'pitchDeg': 12.0,
          'rollDeg': -4.0,
          'yawDeg': 33.0,
        });
      },
    );

    test(
      'loadAsset loads bytes via AssetBundle and forwards to loadBytes',
      () async {
        final engine = SpatialAudioEngine(
          platform: MethodChannelSpatialAudio(),
        );
        addTearDown(engine.dispose);

        final fakeAudio = Uint8List.fromList(<int>[1, 2, 3, 4]);
        final bundle = _TestAssetBundle(<String, Uint8List>{
          'assets/audio/alert.m4a': fakeAudio,
        });

        final source = await engine.loadAsset(
          'assets/audio/alert.m4a',
          id: 'alert_1',
          position: const SpatialVector3(-1.0, 0.0, -2.0),
          volume: 0.7,
          loop: true,
          spatialize: true,
          bundle: bundle,
        );

        expect(source.id, 'alert_1');
        expect(source.position, const SpatialVector3(-1.0, 0.0, -2.0));
        expect(engine.sources.containsKey('alert_1'), isTrue);

        final loadBytesCall = recordedCalls.firstWhere(
          (c) => c.method == 'loadBytes',
        );
        final args = Map<String, dynamic>.from(loadBytesCall.arguments as Map);
        expect(args['fileExtension'], 'm4a');
        expect(args['bytes'], fakeAudio);
        expect(args['volume'], 0.7);
        expect(args['loop'], isTrue);
        expect(args['spatialize'], isTrue);
      },
    );

    test('SpatialAudioSource clamps parameters and tracks removal', () async {
      final engine = SpatialAudioEngine(platform: MethodChannelSpatialAudio());
      addTearDown(engine.dispose);

      final source = await engine.loadFile(
        '/tmp/tone.wav',
        position: const SpatialVector3(0.0, 0.0, -1.0),
      );
      expect(source.id, 'native_src_1');

      await source.play(loop: true);
      await source.pause();
      await source.stop();
      await source.setPosition(const SpatialVector3(2.0, 1.0, -3.0));
      expect(source.position, const SpatialVector3(2.0, 1.0, -3.0));

      await source.setVolume(2.5);
      await source.setRate(10.0);
      await source.setObstruction(-150.0);
      await source.setOcclusion(15.0);
      await source.setRenderingAlgorithm(
        SpatialRenderingAlgorithm.sphericalHead,
      );

      expect(
        recordedCalls
            .firstWhere((c) => c.method == 'setSourceVolume')
            .arguments['volume'],
        1.0,
      );
      expect(
        recordedCalls
            .firstWhere((c) => c.method == 'setSourceRate')
            .arguments['rate'],
        4.0,
      );
      expect(
        recordedCalls
            .firstWhere((c) => c.method == 'setSourceObstruction')
            .arguments['dB'],
        -100.0,
      );
      expect(
        recordedCalls
            .firstWhere((c) => c.method == 'setSourceOcclusion')
            .arguments['dB'],
        0.0,
      );
      expect(
        recordedCalls
            .firstWhere((c) => c.method == 'setSourceRenderingAlgorithm')
            .arguments['algorithm'],
        'sphericalHead',
      );

      await source.remove();
      expect(source.isRemoved, isTrue);
      expect(engine.sources, isEmpty);
      expect(() => source.play(), throwsStateError);
    });

    test(
      'lazy EventChannel subscribes on first listener and cancels when idle',
      () async {
        final eventCalls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventChannelMethod, (
              MethodCall call,
            ) async {
              eventCalls.add(call.method);
              return null;
            });

        final platform = MethodChannelSpatialAudio();
        final engine = SpatialAudioEngine(platform: platform);
        addTearDown(engine.dispose);

        // Accessing stream getter alone does not open native EventChannel.
        final stream = engine.eventStream;
        expect(eventCalls, isEmpty);

        final received = <SpatialAudioEvent>[];
        final sub1 = stream.listen(received.add);
        final sub2 = stream.listen((_) {});
        expect(eventCalls, equals(<String>['listen']));

        await pushNativeEvent(<String, dynamic>{
          'type': 'sourceCompleted',
          'sourceId': 'chime',
        });
        await pushNativeEvent(<String, dynamic>{
          'type': 'interruptionEnded',
          'shouldResume': true,
        });
        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(2));
        expect(
          received[0],
          const SpatialSourceCompletedEvent(sourceId: 'chime'),
        );
        expect(
          received[1],
          const SpatialInterruptionEndedEvent(shouldResume: true),
        );

        // Cancelling one of two listeners keeps EventChannel open.
        await sub1.cancel();
        expect(eventCalls, equals(<String>['listen']));

        // Cancelling final listener tears down EventChannel.
        await sub2.cancel();
        expect(eventCalls, equals(<String>['listen', 'cancel']));

        // Re-listening opens EventChannel again cleanly.
        final sub3 = stream.listen(received.add);
        expect(eventCalls, equals(<String>['listen', 'cancel', 'listen']));
        await sub3.cancel();
        expect(
          eventCalls,
          equals(<String>['listen', 'cancel', 'listen', 'cancel']),
        );
      },
    );

    test(
      'subscribes lazily to underlying SpatialAudioPlatform stream',
      () async {
        final fake = _TrackingFakePlatform();
        addTearDown(fake.close);

        final engine = SpatialAudioEngine(platform: fake);
        addTearDown(engine.dispose);

        expect(fake.eventStreamAccessCount, 0);
        expect(fake.hasListener, isFalse);

        final sub = engine.eventStream.listen((_) {});
        expect(fake.eventStreamAccessCount, 1);
        expect(fake.hasListener, isTrue);

        await sub.cancel();
        expect(fake.hasListener, isFalse);
      },
    );

    test(
      'handles MissingPluginException gracefully without mock handlers',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(controlChannel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(eventChannelMethod, null);

        final engine = SpatialAudioEngine(
          platform: MethodChannelSpatialAudio(),
        );
        addTearDown(engine.dispose);

        expect(await engine.initialize(), isFalse);
        expect(await engine.start(), isFalse);
        expect(
          await engine.getCapabilities(),
          equals(SpatialAudioCapabilities.unsupported),
        );
        final source = await engine.loadBytes(Uint8List.fromList(<int>[1, 2]));
        await source.setPosition(const SpatialVector3(1.0, 0.0, -1.0));
        await source.play();
        await engine.stop();
      },
    );

    test(
      'SpatialAudioEngine.instance remains reusable after dispose()',
      () async {
        final instance = SpatialAudioEngine.instance;
        await instance.initialize();
        await instance.dispose();

        final events = <SpatialAudioEvent>[];
        final sub = instance.eventStream.listen(events.add);
        await pushNativeEvent(<String, dynamic>{
          'type': 'sourceCompleted',
          'sourceId': 'reused',
        });
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();

        expect(
          events,
          equals(<SpatialAudioEvent>[
            const SpatialSourceCompletedEvent(sourceId: 'reused'),
          ]),
        );
      },
    );

    test(
      'removeAllSources() and dispose() mark tracked sources as removed',
      () async {
        final engine = SpatialAudioEngine(
          platform: MethodChannelSpatialAudio(),
        );
        addTearDown(engine.dispose);

        final s1 = await engine.loadFile('/tmp/a.wav');
        final s2 = await engine.loadBytes(Uint8List.fromList(<int>[1, 2, 3]));
        expect(s1.isRemoved, isFalse);
        expect(s2.isRemoved, isFalse);

        await engine.removeAllSources();
        expect(s1.isRemoved, isTrue);
        expect(s2.isRemoved, isTrue);
        expect(engine.sources, isEmpty);
        expect(() => s1.play(), throwsStateError);
        expect(() => s2.setPosition(SpatialVector3.zero), throwsStateError);

        final s3 = await engine.loadFile('/tmp/b.wav');
        expect(s3.isRemoved, isFalse);

        await engine.dispose();
        expect(s3.isRemoved, isTrue);
        expect(engine.sources, isEmpty);
        expect(() => s3.play(), throwsStateError);
      },
    );
  });
}
