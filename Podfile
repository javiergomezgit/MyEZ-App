# Workaround: xcodeproj 1.27.0 is missing object version 70 (Xcode 16 beta/RC).
require 'xcodeproj'
module ::Xcodeproj
  module Constants
    patched = COMPATIBILITY_VERSION_BY_OBJECT_VERSION.dup
    patched[70] = 'Xcode 16.0'
    send(:remove_const, :COMPATIBILITY_VERSION_BY_OBJECT_VERSION)
    COMPATIBILITY_VERSION_BY_OBJECT_VERSION = patched.freeze
  end
end

# Uncomment the next line to define a global platform for your project
platform :ios, '16.0'

post_install do |installer|
  installer.pods_project.targets.each do |t|
    t.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.0'
    end
  end
end

target 'MyEZ' do
  # Comment the next line if you're not using Swift and don't want to use dynamic frameworks
  use_frameworks!

  # Pods for MyEZ
  #pod 'Firebase/Core'
  pod 'Firebase/Auth'
  pod 'Firebase/Database'
  pod 'Firebase/Storage'
  pod 'Firebase/Messaging'
  #pod 'Firebase/InAppMessagingDisplay'

  # Removed 2026-11-13: NVActivityIndicatorView, SCLAlertView, lottie-ios and SwiftyJSON
  # had no import anywhere in the app but were still built and bundled.
  pod 'IQKeyboardManagerSwift'
  pod 'YPImagePicker'
  pod 'Kingfisher', '~> 8.0'
end
