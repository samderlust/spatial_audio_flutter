Pod::Spec.new do |s|
  s.name             = 'spatial_audio_flutter'
  s.version          = '0.1.1'
  s.summary          = 'Native 3D spatial audio engine (AVAudioEngine & AVAudioEnvironmentNode) for Flutter.'
  s.description      = <<-DESC
Native 3D spatial audio engine using Apple's AVAudioEngine and AVAudioEnvironmentNode
with HRTF rendering, automatic mono downmix, reverb, and head-tracking orientation parity.
                       DESC
  s.homepage         = 'https://github.com/samderlust/spatial_audio_flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'samderlust' => 'dev@samderlust.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'spatial_audio_flutter/Sources/spatial_audio_flutter/**/*.swift'
  s.resource_bundles = {'spatial_audio_flutter_privacy' => ['spatial_audio_flutter/Sources/spatial_audio_flutter/PrivacyInfo.xcprivacy']}
  s.dependency 'Flutter'
  s.platform         = :ios, '14.0'
  s.frameworks       = 'AVFoundation'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
