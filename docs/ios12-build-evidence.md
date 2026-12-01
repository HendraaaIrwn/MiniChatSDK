# iOS 12 deployment evidence

On 2026-12-01 WIB, the `MiniChatExample` consumer built and linked on the Sonoma VM with macOS 14.8.3 (23J220), Xcode 15.4 (15F31d), Apple Swift 5.10, and the iOS 17.5 SDK. The resolved Starscream pin was 4.0.8 at `c6bfd1af48efcc9a9ad203665db12375ba6b145a`.

| Verified checkout | Input revision | Build and link | Effective target | Mach-O minimum | App minimum |
| --- | --- | --- | --- | --- | --- |
| M1 diagnostic consumer | `a180aba` with its T05 patch | Pass | 12.0 | 12.0 | 12.0 |
| M4 adapter and consumer | `1f43c83` with its T05 patch | Pass | 12.0 | 12.0 | 12.0 |
| M12 integrated consumer | `9d6888e` with its T05 patch | Pass | 12.0 | 12.0 | 12.0 |
| M12 standard manifest | `d0a9d79`, without a patch | Pass | 12.0 | 12.0 | 12.0 |

On 2026-12-02 WIB, the public M12 checkout at `548dbb9` also built and linked on the same Sonoma/Xcode pairing. The build used the project deployment setting with signing disabled, and the effective setting, app plist, and Mach-O all reported iOS 12.0.

The device build used the checked-in deployment setting and disabled signing. For each checkout, Xcode reported `BUILD SUCCEEDED`. The build settings reported `IPHONEOS_DEPLOYMENT_TARGET = 12.0`, `vtool` reported `minos 12.0`, and the application plist reported `MinimumOSVersion = 12.0`.

```bash
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'generic/platform=iOS' -derivedDataPath DerivedData/ReviewerIOS12 \
  CODE_SIGNING_ALLOWED=NO build
xcrun vtool -show-build DerivedData/ReviewerIOS12/Build/Products/Debug-iphoneos/MiniChatExample.app/MiniChatExample
/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' \
  DerivedData/ReviewerIOS12/Build/Products/Debug-iphoneos/MiniChatExample.app/Info.plist
```

The device build verifies compile and link. The real echo checks ran on newer simulators. **iOS 12 runtime was not tested.**
