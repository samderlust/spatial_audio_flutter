## 0.1.1

- Fixed Buy Me a Coffee badge URL in `README.md` using `shields.io` and added `funding` metadata in `pubspec.yaml`.

## 0.1.0

- Initial release of `spatial_audio_flutter` for iOS 14+ and macOS 14+.
- Implemented `SpatialAudioEngine`, `SpatialAudioSource`, and `SpatialOrbitController`.
- Added `AVAudioEngine` + `AVAudioEnvironmentNode` + `AVAudioPlayerNode` + `AVAudioUnitVarispeed` native plugin with automatic stereo-to-mono float32 downmix when `spatialize` is enabled.
- Added 100% head-orientation sign parity with `airpods_motion_flutter` (`yawDeg`, `pitchDeg`, `rollDeg`).
- Added iOS `AVAudioSession` setup/route/interruption handling and macOS CoreAudio default output capability detection.
- Added interactive 2D top-down 3D sound stage example app and unit test suite.
