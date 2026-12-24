version = File.read(File.join(__dir__, '..', 'pubspec.yaml'))[/^version: *(\S+)/, 1]

Pod::Spec.new do |s|
  s.name             = 'bg_location_core'
  s.version          = version
  s.summary          = 'Headless background location tracking: battery-aware, offline-first.'
  s.homepage         = 'https://github.com/chanphiromsok/flutter-bg-location-core'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = 'bg_location_core'
  s.source           = { :path => '.' }
  s.source_files     = 'bg_location_core/Sources/bg_location_core/**/*.swift'
  # The engine: a prebuilt binary, replaced with scripts/update-engine.sh. It carries its own privacy manifest.
  s.vendored_frameworks = 'bg_location_core/Frameworks/BgLocationNative.xcframework'
  s.dependency 'Flutter'
  s.platform         = :ios, '16.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
