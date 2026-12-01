# Compatibility evidence

## T01 · Environment inventory (2026-12-01 WIB)

- Local host: arm64, macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Apple Swift 6.4.2.
- Installed iOS simulator runtime: 27.2. The connected physical iPhone reported iOS 27.2.1. No iOS 12 device was discovered.
- Apple lists iOS 15–27 as the deployment range for Xcode 27.2. The reference environment for T05 is Xcode 15.4 on macOS Sonoma 14.x, with deployment support for iOS 12–17.5. Access to a compatible Mac or runner remains unconfirmed. [Apple Xcode support matrix](https://developer.apple.com/xcode/system-requirements/)
- Inventory commands ran successfully: `sw_vers`, `uname -m`, `xcodebuild -version`, `swift --version`, `xcrun simctl list runtimes`, and `xcrun xcdevice list --timeout 3`.

## T02 · Bootstrap

Ponytail full was loaded before writing Swift. [Ponytail revision ebd8654](https://github.com/DietrichGebert/ponytail/blob/ebd8654c2c627f721eb8f9c0d1bd4090a29f9e10/skills/ponytail/SKILL.md)

`swift package dump-package` confirmed iOS 12.0, Swift 5 language mode, and the `MiniChatSDK` library product. `git check-ignore -v` confirmed example paths for caches, IDE state, Node dependencies, and local environment files.

## T03 · Example consumer (2026-12-01 WIB)

- Project: `Example/MiniChatExample.xcodeproj`. Shared scheme: `MiniChatExample`. The local package resolved from `..`. Both project configurations set iOS 12.0.
- On local Xcode 27.2, a simulator build with the checked-in deployment setting failed because the supported simulator range starts at iOS 15.0.
- A development-only simulator build used the command-line override `IPHONEOS_DEPLOYMENT_TARGET=15.0`. Build and link succeeded, and `simctl install` and `simctl launch` opened the SDK controller on iPhone 18 Pro, iOS 27.2. A screenshot confirmed the navigation title and SDK-owned label. Simulator signing is disabled in the project settings.
- The example uses a single `UIWindowScene` on iOS 13+ after iOS 27 rejected an AppDelegate-only launch. The iOS 12 launch path uses `AppDelegate`. [Apple UIKit scene lifecycle](https://developer.apple.com/documentation/uikit/transitioning-to-the-uikit-scene-based-life-cycle)
- Build/link at deployment target iOS 12 remains pending at T05. iOS 12 runtime remains untested.

```bash
xcodebuild -project Example/MiniChatExample.xcodeproj -list
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample -showdestinations
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'platform=iOS Simulator,id=3930EC47-1F88-4E18-8D3E-08F554303D53' \
  -derivedDataPath DerivedData IPHONEOS_DEPLOYMENT_TARGET=15.0 build
xcrun simctl install 3930EC47-1F88-4E18-8D3E-08F554303D53 \
  DerivedData/Build/Products/Debug-iphonesimulator/MiniChatExample.app
xcrun simctl launch 3930EC47-1F88-4E18-8D3E-08F554303D53 org.minichat.sdk.example
```
