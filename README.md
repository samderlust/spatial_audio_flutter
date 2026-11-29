# spatial_audio_flutter

[![pub package](https://img.shields.io/pub/v/spatial_audio_flutter.svg)](https://pub.dev/packages/spatial_audio_flutter)
[![style: flutter_lints](https://img.shields.io/badge/style-flutter__lints-0175C2.svg)](https://pub.dev/packages/flutter_lints)
[![platform: iOS | macOS](https://img.shields.io/badge/platform-iOS%20%7C%20macOS-lightgrey.svg)](https://pub.dev/packages/spatial_audio_flutter)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black)](https://www.buymeacoffee.com/samderlust)

Native 3D spatial audio engine for **iOS 14+ and macOS 14+** powered by Apple's `AVAudioEngine`, `AVAudioEnvironmentNode` (HRTF / Personalized Spatial Audio), and `AVAudioPlayerNode` with zero third-party native dependencies.

## Features

- **Zero Third-Party Native Footprint**: Built purely on Apple's `AVFoundation` (and `CoreAudio` on macOS) with both CocoaPods and Swift Package Manager (SPM) + `PrivacyInfo.xcprivacy`.
- **Automatic Mono Downmix for Spatialization**: `AVAudioEnvironmentNode` only spatializes mono sources under `HRTFHQ`. When `spatialize: true` (default), stereo or multichannel assets and files are automatically downmixed to a mono float32 `AVAudioPCMBuffer` before playback.
- **100% Coordinate & Sign Parity with `airpods_motion_flutter`**:
  - Right-handed meters: `+X` = right, `+Y` = up, `-Z` = forward (`AVAudio3DPoint`).
  - Listener orientation: `pitchDeg` (`+Up / -Down`), `rollDeg` (`+Tilt Right / -Tilt Left`), `yawDeg` (`-Left / +Right`).
- **Per-Source 3D Controls**: Position, volume (`0..1`), playback rate (`0.25..4.0` via `AVAudioUnitVarispeed`), obstruction (`-100..0` dB), occlusion (`-100..0` dB), rendering algorithm (`hrtfHQ`, `hrtf`, `sphericalHead`, `equalPowerPanning`, `stereoPassThrough`, `auto`), gapless looping, and `sourceCompleted` events.
- **Environment Reverb & Distance Attenuation**: Configure `SpatialReverbPreset` (`smallRoom` through `cathedral` and `plate`) and `SpatialDistanceModel` (`inverse`, `linear`, `exponential`).
- **Pure-Dart 3D Orbit Animator**: `SpatialOrbitController` moves any `SpatialAudioSource` smoothly around the listener on a 3D circular trajectory.

---

## Platform Setup

### iOS (`ios/Podfile`)

Ensure the minimum deployment target is iOS 14.0 or higher:

```ruby
platform :ios, '14.0'
```

### macOS (`macos/Podfile`)

Ensure the minimum deployment target is macOS 14.0 or higher:

```ruby
platform :osx, '14.0'
```

---

## Quick Start

```dart
import 'package:spatial_audio_flutter/spatial_audio_flutter.dart';

Future<void> playSpatialAudio() async {
  final engine = SpatialAudioEngine();
  await engine.initialize(
    config: const SpatialAudioConfig(
      defaultRenderingAlgorithm: SpatialRenderingAlgorithm.hrtfHQ,
      reverb: SpatialReverbConfig(
        enabled: true,
        preset: SpatialReverbPreset.mediumRoom,
        levelPercent: 25,
      ),
    ),
  );
  await engine.start();

  final source = await engine.loadAsset(
    'assets/audio/chime.wav',
    position: const SpatialVector3(1.5, 0.0, -2.0),
    loop: true,
  );
  await source.play();
}
```

## Head-Tracked Spatial Audio with `airpods_motion_flutter`

`spatial_audio_flutter` shares identical coordinate and Euler sign conventions with [`airpods_motion_flutter`](https://pub.dev/packages/airpods_motion_flutter), so you can pipe live AirPods head orientation straight into the listener in 4 lines:

```dart
airpods.motionStream.listen((sample) {
  engine.setListenerOrientation(
    pitchDeg: sample.pitchDeg,
    rollDeg: sample.rollDeg,
    yawDeg: sample.yawDeg,
  );
});
```

---

## 3D Orbit Animation

```dart
final orbit = SpatialOrbitController(
  source: source,
  radiusMeters: 2.0,
  revolutionsPerMinute: 6.0,
  clockwise: true,
);
orbit.start();
```
