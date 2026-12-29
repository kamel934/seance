# VLC 4 pour iPhone, tel que VideoLAN le publie. La somme de contrôle garantit le fichier.
Pod::Spec.new do |s|
  s.name = 'VLCKit'
  s.version = '4.0.0-b1'
  s.summary = 'libVLC pour iOS.'
  s.homepage = 'https://code.videolan.org/videolan/VLCKit'
  s.license = { type: 'LGPL v2.1', file: 'COPYING.txt' }
  s.authors = 'VideoLAN'
  s.source = {
    http: 'https://download.videolan.org/cocoapods/prod/VLCKit-4.0-20261217-1231.zip',
    sha256: 'e591ce378ebcb8ee3f8d1317b880cfd9aa40d52a5572a1cf322c8b90de681270'
  }
  s.ios.deployment_target = '15.0'
  s.vendored_frameworks = 'VLCKit.xcframework'
end
