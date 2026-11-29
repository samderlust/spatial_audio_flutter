// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "spatial_audio_flutter",
  platforms: [
    .macOS("14.0")
  ],
  products: [
    .library(name: "spatial-audio-flutter", targets: ["spatial_audio_flutter"])
  ],
  dependencies: [],
  targets: [
    .target(
      name: "spatial_audio_flutter",
      dependencies: [],
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ]
    )
  ]
)
