# Compatibility evidence

## T01 · Environment inventory (2026-12-01 WIB)

- Local host: arm64, macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Apple Swift 6.4.2.
- Installed iOS simulator runtime: 27.2. The connected physical iPhone reported iOS 27.2.1. No iOS 12 device was discovered.
- Apple lists iOS 15–27 as the deployment range for Xcode 27.2. The reference environment for T05 is Xcode 15.4 on macOS Sonoma 14.x, with deployment support for iOS 12–17.5. Access to a compatible Mac or runner remains unconfirmed. [Apple Xcode support matrix](https://developer.apple.com/xcode/system-requirements/)
- Inventory commands ran successfully: `sw_vers`, `uname -m`, `xcodebuild -version`, `swift --version`, `xcrun simctl list runtimes`, and `xcrun xcdevice list --timeout 3`.

## T02 · Bootstrap

Ponytail full was loaded before writing Swift. [Ponytail revision ebd8654](https://github.com/DietrichGebert/ponytail/blob/ebd8654c2c627f721eb8f9c0d1bd4090a29f9e10/skills/ponytail/SKILL.md)
