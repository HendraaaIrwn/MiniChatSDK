# MiniChatSDK

MiniChatSDK is a Swift Package that provides a UIKit chat screen for a WebSocket echo service. It includes an in-memory outbox, ordered delivery, bounded reconnect, and a two-screen example app that consumes the package through its public API.

The standard package includes Starscream 4.0.8 and powers the live example. The consumer builds and links for iOS 12.0 with Xcode 15.4. Runtime on an iOS 12 device remains untested. [Deployment evidence](#clean-clone-verification)

## Quick start

The commands below were verified with Xcode 27.2 (27B52), Apple Swift 6.4.2, and an iPhone 17e or iPhone 18 Pro simulator running iOS 27.2. The server used Node.js 26.13.1, npm 11.20.0, and `ws` 8.23.1 from `Server/package-lock.json`. Install an iOS simulator runtime in Xcode before running the example.

In the first terminal, clone the repository.

```bash
git clone https://github.com/HendraaaIrwn/MiniChatSDK.git
cd MiniChatSDK
```

```bash
(cd Server && npm ci && npm start)
```

The server prints `MiniChat echo listening on ws://127.0.0.1:8080`. Keep this terminal running for the demo.

In a second terminal, enter the repository root, list the simulators, and select the UDID of an installed iPhone 17e or iPhone 18 Pro. Replace `YOUR_SIMULATOR_UDID` before running the remaining commands.

```bash
xcrun simctl list devices available
SIMULATOR_UDID=YOUR_SIMULATOR_UDID
xcrun simctl bootstatus "$SIMULATOR_UDID" -b

xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -resolvePackageDependencies -derivedDataPath DerivedData/ReviewerDemo
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/ReviewerDemo IPHONEOS_DEPLOYMENT_TARGET=15.0 build

open "$(dirname "$(xcode-select -p)")/Applications/DeviceHub.app"
xcrun simctl install "$SIMULATOR_UDID" \
  DerivedData/ReviewerDemo/Build/Products/Debug-iphonesimulator/MiniChatExample.app
xcrun simctl launch "$SIMULATOR_UDID" org.minichat.sdk.example
```

Select the booted simulator in Device Hub and tap **Open Chat** with the default endpoint. Once the socket handshakes, the screen shows **Connected** and **No messages yet**. Send `Hello` and look for a right-aligned outgoing bubble marked **Sent** and one left-aligned echo. The iOS 15 command-line override applies to this Xcode 27.2 simulator build. The checked-in deployment target is iOS 12. [Apple Device Hub guide](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub)

### Three- to five-minute demo after setup

1. Send a short message and a multiline message. Check that each **Sent** bubble has a matching echo. Rapidly tap **Send** on one draft and look for a single outgoing message.
2. Stop the server with Control-C. Keep the chat open, send `A`, `B`, and `C`, and check that they enter the queue. Restart with `(cd Server && npm start)` from the repository root before five automatic retries are exhausted. Check that `A`, `B`, and `C` become **Sent** and that their echoes arrive in that order.
3. Stop the server again. Queue `D` and `E`, then wait for **Connection lost**. The five backoffs total 31 seconds, plus any time spent connecting. Restart the server, tap **Retry**, and check that the same pending messages are sent in order. The Retry button disappears as the new connection starts.

For a physical-device demo, bind the server to a reachable Mac LAN address with `MINICHAT_HOST=<mac-lan-ip> npm start` and use `ws://<mac-lan-ip>:8080` on the device. Configure local network access in the demo host if required. The SDK leaves TLS verification and host network policy at their defaults. Use `wss` for remote endpoints.

## Integrate with UIKit

Add the `MiniChatSDK` Swift Package product to the host target. Hosts use two public methods on the main actor. `configure(url:)` validates and stores an absolute `ws` or `wss` endpoint. `makeChatViewController()` throws until an endpoint has been configured and captures the current URL for a new independent session. Changing the endpoint affects controllers created after the change.

```swift
import MiniChatSDK
import UIKit

@MainActor
func openMiniChat(in navigationController: UINavigationController, endpoint: URL) {
    do {
        try MiniChat.configure(url: endpoint)
        let chat = try MiniChat.makeChatViewController()
        navigationController.pushViewController(chat, animated: true)
    } catch {
        let alert = UIAlertController(
            title: "Unable to open chat",
            message: error.localizedDescription,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        navigationController.present(alert, animated: true)
    }
}
```

The host owns navigation and configuration errors. The SDK owns connection feedback, Retry, draft validation, and message rendering. The local package reference and shared `MiniChatExample` scheme are checked in. Simulator builds require no signing credentials. [Example consumer](Example/MiniChatExample/EndpointViewController.swift)

## Design and delivery guarantees

- **MVVM and session ownership.** The facade assembles one controller, view model, store, and connection manager per session. The view model owns the draft and exposes immutable snapshots. The store owns message history and pending IDs. The connection manager owns transport, deadlines, retries, and draining. UIKit renders snapshots and forwards user and lifecycle events. [Source](Sources/MiniChatSDK)
- **Echo acknowledgement and FIFO.** The client sends UTF-8 JSON with a UUID `id` and a `text` field. One queue head can be in flight. A matching echo for that head on the current connection marks the outgoing message **Sent**, removes it from the queue, and adds one incoming bubble. A write callback cannot confirm delivery. Reconnect resends the same pending ID before the next one. [Connection manager](Sources/MiniChatSDK/Networking/ConnectionManager.swift)
- **Deadlines and retry budget.** Connect and echo acknowledgement each have a 10-second deadline. Automatic retries use delays of 1, 2, 4, 8, and 16 seconds. The counter advances when the attempt starts. A matching echo or 10 continuous seconds connected with an empty outbox proves the current connection healthy and restores the budget. A handshake alone leaves the budget intact. Manual Retry restores the budget and requeues failed entries in order.
- **Storage and frame limits.** The outbox and history live in memory for the controller session. The outbox holds up to 100 pending entries, including failed ones. Text is limited to 2,000 Swift characters and 16 KiB of UTF-8. The SDK rejects text frames above 64 KiB before JSON decoding. The local server also enforces a 64 KiB WebSocket payload cap and closes binary frames. Starscream delivers complete messages to the adapter, so the SDK cap applies after the transport has assembled incoming data. [Store](Sources/MiniChatSDK/Storage/MessageStore.swift) · [Echo server](Server/server.js)
- **Lifecycle.** Backgrounding closes the active socket and retains the queue. On foreground, a previously proven healthy connection gets one immediate attempt. Interrupted or unproven connections use the remaining retry budget. A cancelled back gesture or temporary overlay keeps the session. A completed dismissal stops the session and discards its in-memory data. Process termination also loses that data. [UIKit lifecycle](Sources/MiniChatSDK/Chat/ChatSessionLifecycle.swift)

The transport is Starscream **4.0.8**, resolved at `c6bfd1af48efcc9a9ad203665db12375ba6b145a`. The adapter selects its custom engine. Confirm that revision during package resolution. [Example lockfile](Example/MiniChatExample.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) · [Upstream source](https://github.com/daltoniam/Starscream/tree/c6bfd1af48efcc9a9ad203665db12375ba6b145a)

### Known limits and priorities

1. Verify the runtime on an iOS 12 device when available. The iOS 12 build and link test passed on Xcode 15.4.
2. Enforce the incoming byte cap in the transport before message assembly. The SDK currently caps decoding, and the demo server caps its own ingress.
3. Add server-side idempotency keyed by message UUID before using the client for side-effecting delivery. A lost echo can cause the server to receive the same logical message again. The client suppresses duplicate acknowledgements within the current session.
4. Add a heartbeat for half-open connections. Active sends have an acknowledgement deadline. A silent idle socket can remain apparently connected until the next operation.
5. Review the exact Starscream pin for production integration. A host that requires an incompatible Starscream version can encounter a SwiftPM resolution conflict.
6. Backgrounding suspends the socket. Delivery during background execution is outside the SDK guarantees. Evaluate persistent outbox storage and history pagination separately for sessions that must survive process termination or grow over time.

## Verification

From the repository root, select the same simulator UDID and use the checked-in manifest for the deterministic test suite. The suite uses fake time and a mock transport. The lint commands require SwiftLint 0.65.1 and Nick Lockwood SwiftFormat 0.64.7 on your PATH.

```bash
xcodebuild -list
xcodebuild -scheme MiniChatSDK -showdestinations
xcodebuild -scheme MiniChatSDK -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/ReviewerTests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/ReviewerExample IPHONEOS_DEPLOYMENT_TARGET=15.0 build
swiftformat Sources Tests Example Package.swift --lint
swiftlint lint --strict --config .swiftlint.yml
```

### iOS 12 deployment gate

Run the device build from the repository root. Select a toolchain that supports deployment to iOS 12, such as Xcode 15.4 on Sonoma. This command checks build and link. Runtime verification requires an iOS 12 device.

```bash
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'generic/platform=iOS' -derivedDataPath DerivedData/ReviewerIOS12 \
  CODE_SIGNING_ALLOWED=NO build
```

### Verification evidence

| Check | Status | Evidence |
| --- | --- | --- |
| Package XCTest | Pass | 47 tests, 0 failures on iPhone 17e Simulator, iOS 27.2. |
| UT-01–03 | Pass | Five-attempt exhaustion, offline FIFO drain, and handshake/reconnect transitions. [Tests](Tests/MiniChatSDKTests) |
| UT-04–06 | Pass | Stable pending IDs, acknowledgement and health-proof behavior, failed queue, and manual Retry. [SDK tests](Tests/MiniChatSDKTests) |
| UT-07–09 | Pass | Duplicate, cancelled, and stale events, deadline races, invalid frames, and matching-echo validation. [Delivery tests](Tests/MiniChatSDKTests/ConnectionManagerDeliveryTests.swift) |
| UT-10–12 | Pass | Draft validation and deduplication, URL validation and independent controller snapshots, and lifecycle retry accounting. [Lifecycle tests](Tests/MiniChatSDKTests/ConnectionManagerLifecycleTests.swift) |
| Example schemes, package resolution and lint | Pass | Build and launch of the shared example scheme on the simulator. SwiftLint 0.65.1 strict and SwiftFormat 0.64.7 lint passed. |
| MT-01, MT-05, MT-06 | Pass | Connect/empty state, FIFO after server restart, and exhaustion followed by one manual Retry connection. |
| MT-02 | Pass on milestone build | Message directions, multiline text, long-word wrapping and row reuse, and correct echo and status. Emoji and exact Unicode preservation were also checked by XCTest. |
| MT-03, MT-04 | Pass on milestone build | Portrait and landscape keyboard, drag-to-dismiss, iPad floating keyboard, and reading position during delayed echoes. Physical keyboard untested. |
| MT-07 | Pass on milestone build | Rapid tap, whitespace, oversized drafts, and full queue. |
| MT-08 | Pass on milestone build | Cancelled and completed back gestures, modal dismissal, independent reopen, and foreground resend with the same ID. |
| MT-09 | Pass | Light and dark, largest Dynamic Type, and automated accessibility checks passed. A VoiceOver walkthrough on iPhone 17 confirmed the controls and both message directions. |
| iOS 12 build and link | Pass | Xcode 15.4 on Sonoma built the standard consumer. Build settings, app plist, and Mach-O minimum were 12.0. |
| MT-10 clean-clone sign-off | Pass | The simulator demo and tests use the standard manifest. The iOS 12 consumer built and linked on Sonoma. |
| MT-11 iOS 12 runtime | Not run | No iOS 12 device was available. |

### Clean-clone verification

On 2026-12-02 WIB, a public clean clone of `main` at [`59e8468`](https://github.com/HendraaaIrwn/MiniChatSDK/commit/59e846896f3d6452be98cc477b51a8f76c6837d9) resolved the checked-in Starscream 4.0.8 pin. Xcode 27.2 (27B52) ran 47 XCTest cases with zero failures on iPhone 17e Simulator, iOS 27.2. The shared example build, `npm ci`, SwiftFormat 0.64.7, and SwiftLint 0.65.1 strict passed. The checkout remained clean.

The example built from the same checkout passed a live replay on iPhone 18 Pro Simulator, iOS 27.2, using the checked-in echo server. The replay covered short and multiline messages, a single send from a double tap, FIFO delivery after automatic recovery, and manual Retry after exhaustion.

Xcode 15.4 on Sonoma 14.8.3 built and linked the same revision with the checked-in deployment target. The effective setting, Mach-O, and app plist reported iOS 12.0. **iOS 12 runtime was not tested.** A separate VoiceOver walkthrough on iPhone 17 with iOS 27.2.1 confirmed the connection status, input, Send control, and both message directions.

| P0 acceptance group | Review outcome |
| --- | --- |
| GIT-01–02, DOC-01–02 | Public clone, incremental history, shared scheme, server lockfile, and reviewer instructions checked. |
| PKG-01–03, API-01–03 | Manifest, package consumer, and configuration tests passed. PKG-03 build and link passed on Xcode 15.4. The iOS 12 runtime result is recorded separately. |
| UI-01–09 | Simulator appearance and accessibility checks and a physical VoiceOver walkthrough passed. iOS 12 device appearance remains untested. |
| NET-01–06, QUE-01–05, EX-01–03 | Deterministic regressions and the live reviewer replay cover connection, recovery, FIFO, and demo flows with the regular manifest. |
| TST-01–03, ARC-01–03, QLT-01–03 | XCTest, lifecycle and ownership review, and quality checks are documented. Ponytail full was applied during bootstrap. [Ponytail revision](https://github.com/DietrichGebert/ponytail/blob/ebd8654c2c627f721eb8f9c0d1bd4090a29f9e10/skills/ponytail/SKILL.md) |

For future replays, record the commit, toolchain, simulator or device, resolved dependency revision, and outcomes of the verification commands and demo steps. Record build and link results separately from device runtime results. [PRD](docs/PRD.md)
