# Compatibility evidence

The current manifest pins Starscream 4.0.8. Xcode 15.4 on Sonoma built and linked the standard consumer for iOS 12.0. The milestone reports below retain the outcomes from their original runs. [Current deployment evidence](ios12-build-evidence.md)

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

## T04 · Local echo server (2026-12-01 WIB)

`npm ci` and `npm start` passed on Node.js 26.13.1 with npm 11.20.0 and locked `ws` 8.23.1. The default endpoint is `ws://127.0.0.1:8080`. `MINICHAT_HOST` can select a trusted LAN bind address when testing a physical device.

A local two-client smoke check confirmed verbatim UTF-8 echo only to the sender, acceptance at 64 KiB, rejection above 64 KiB with close code 1009, and binary rejection with close code 1003. SIGINT closed an active client and a new server process immediately reused port 8080 and echoed again.

## T05 · Starscream transport spike (2026-12-01 WIB)

| Evidence | Result |
|---|---|
| Dependency review and resolution | Xcode resolved Starscream 4.0.8 at commit `c6bfd1af48efcc9a9ad203665db12375ba6b145a` in the spike checkout. The manifest declares Swift tools 5.3 and no Apple-platform dependency. Its conditional `swift-nio-zlib-support` entry is Linux-only. The license is Apache 2.0. |
| Engine used | The probe passed `useCustomEngine: true`. Upstream selects `WSEngine` with `TCPTransport` on iOS 12 and later on this path. The probe kept Starscream's default security configuration. |
| Simulator transport | Passed on iPhone 17e, iOS 27.2, Xcode 27.2, with the iOS 15 simulator build override. The app logged handshake, write completion, exact matching text echo, and local cancellation after disconnect. A temporary server close observer confirmed close code 1000. |
| iOS 12 build and link | Pending. The local `generic/platform=iOS` build was attempted with deployment 12.0. Xcode 27.2 refused the 12.0 deployment target before compilation because its supported range starts at 15.0. |
| iOS 12 runtime | Not tested. No iOS 12 device was available. |

[Starscream source and license at the resolved revision](https://github.com/daltoniam/Starscream/tree/c6bfd1af48efcc9a9ad203665db12375ba6b145a) · [Apple Xcode support matrix](https://developer.apple.com/xcode/system-requirements/)

Replay the original SDK diagnostic probe from [commit `a180aba`](https://github.com/HendraaaIrwn/MiniChatSDK/blob/a180aba/docs/spikes/t05-starscream.patch) in a disposable checkout. The [M12 candidate patch](https://github.com/HendraaaIrwn/MiniChatSDK/blob/9d6888e/docs/spikes/t05-starscream.patch) was used before the dependency was activated in the standard manifest. The regular manifest awaits iOS 12 deployment evidence.

```bash
git apply docs/spikes/t05-starscream.patch
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -resolvePackageDependencies
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'generic/platform=iOS' -showBuildSettings
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

Run the deployment commands on Xcode 15.4/Sonoma or another supported pairing. For the original M1 simulator probe, start T04 with `cd Server && npm ci && npm start`, build for an available iOS simulator, launch the example, and tap Open Chat with the default endpoint. Use `log show` inside that simulator with the predicate `subsystem == "org.minichat.sdk.example" AND category == "TransportSpike"`. The successful probe displays “WebSocket spike passed.” Xcode 27.2 requires `IPHONEOS_DEPLOYMENT_TARGET=15.0` for this local simulator-only replay.

## T06 · XCTest and quality tooling (2026-12-01 WIB)

Xcode 27.2 (27B52) ran the package scheme `MiniChatSDK` on iPhone 17e Simulator, iOS 27.2. `MiniChatSmokeTests.testFactoryCreatesIndependentChatControllers` passed (1 test, 0 failures). The example consumer build passed on the same simulator. Both runs used the local iOS 15 simulator build override. The package and example still declare iOS 12.

SwiftLint 0.65.1 strict lint and Nick Lockwood SwiftFormat 0.64.7 lint passed for the four project Swift files. SwiftFormat uses `--trailing-commas never` to match SwiftLint's default `trailing_comma` rule.

```bash
xcodebuild -scheme MiniChatSDK \
  -destination 'platform=iOS Simulator,id=0AAC3F31-211F-4B96-8E09-A4F342C2BF5E' \
  -derivedDataPath DerivedData/T06-tests IPHONEOS_DEPLOYMENT_TARGET=15.0 \
  -parallel-testing-enabled NO test
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'platform=iOS Simulator,id=0AAC3F31-211F-4B96-8E09-A4F342C2BF5E' \
  -derivedDataPath DerivedData/T06-example IPHONEOS_DEPLOYMENT_TARGET=15.0 build
swiftformat Sources Tests Example Package.swift --lint
swiftlint lint --strict --config .swiftlint.yml
```


## T07 · Public configuration (2026-12-01 WIB)

- UT-11 passed in the `MiniChatSDK` XCTest scheme on iPhone 17e Simulator iOS 27.2. It verified the unconfigured error, accepted endpoints, rejected schemes/hosts/fragments/credentials/ports and relative URLs, preservation of the previous endpoint, and URL snapshots on distinct controllers.
- The `MiniChatExample` consumer scheme built successfully. A disposable XCUITest harness on iPhone 18 Pro Simulator iOS 27.2 verified the default URL, the alert for an invalid scheme, retention of the input after dismissing the alert, and navigation to the SDK chat screen after correcting the URL.
- XCTest, the example build, and the UI check used Xcode 27.2 with the simulator-only iOS 15 deployment override. SwiftLint strict and SwiftFormat lint passed. The iOS 12 deployment gate remains recorded under T05.

## T08 · WebSocket transport adapter (2026-12-01 WIB)

The SDK defines a main-actor transport contract. The Starscream adapter creates a socket per instance, reports handshake and received frames, and funnels error, peer close, or unexpected cancellation into one terminal event. Intentional disconnect detaches the callback before closing. The adapter ignores vendor reconnect hints and leaves retry policy to the connection manager.

Starscream 4.0.8 matches TLS schemes case-sensitively. The facade stores lowercase schemes so a valid uppercase `WSS` endpoint uses TLS. The adapter keeps Starscream's default certificate verification and leaves the host ATS configuration intact. [Upstream scheme detection and TLS trust at the reviewed revision](https://github.com/daltoniam/Starscream/tree/c6bfd1af48efcc9a9ad203665db12375ba6b145a/Sources)

The adapter is compiled when Starscream is present. The [historical T05 spike patch](https://github.com/HendraaaIrwn/MiniChatSDK/blob/9d6888e/docs/spikes/t05-starscream.patch) enables the exact candidate in a disposable checkout. The shared package manifest is still awaiting iOS 12 build/link evidence before activation of the dependency.

The example built with the candidate linked, and the standard SDK test scheme passed UT-11. These checks used Xcode 27.2 and deployment override iOS 15 for the iOS 27.2 simulator. SwiftFormat lint and SwiftLint strict also passed.

Four transport smoke checks ran on iPhone 18 Pro Simulator iOS 27.2 in the disposable candidate checkout. The adapter completed a real handshake and exact text echo against the T04 server, which observed a client close with code 1000. A controlled peer sent binary data followed by a close, yielding one invalid-frame event and one terminal event. A rejected HTTP upgrade yielded one error terminal event. A self-signed local TLS endpoint rejected the handshake and recorded `ERR_SSL_TLS_ALERT_CERTIFICATE_UNKNOWN`. No WebSocket upgrade occurred. Starscream did not deliver an immediate terminal event for that TLS failure during the observation, so the T09 connect deadline remains necessary.

## T09 · Connection handshake and deadline (2026-12-01 WIB)

The main-actor connection manager creates one transport for the session's initial attempt and registers a 10-second deadline before starting the transport. Handshake success cancels the deadline. Timeout, termination, and explicit stop invalidate the generation and timer token before disconnecting. The connection manager publishes `failed` on an unexpected failure at this stage. Automatic retry is tracked in T10.

- Eight XCTest cases passed on iPhone 17e Simulator iOS 27.2, including UT-11 and seven deterministic connection tests. The connection tests cover synchronous and delayed handshake events, duplicate events, connect timeout, stop during connection, reentrant stop before connect, and deinit cleanup.
- A separate smoke test in a disposable candidate checkout used the real GCD scheduler, Starscream 4.0.8, and the T04 local server. The manager reached connected after handshake, the transport received the matching echo, and explicit stop returned the state to idle.
- The example build, SwiftLint strict, and SwiftFormat lint passed. Xcode 27.2 used deployment overrides for local simulator checks only. The iOS 12 gate remains open.

```bash
xcodebuild -scheme MiniChatSDK \
  -destination 'platform=iOS Simulator,id=0AAC3F31-211F-4B96-8E09-A4F342C2BF5E' \
  -derivedDataPath DerivedData/T07-tests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'platform=iOS Simulator,id=0AAC3F31-211F-4B96-8E09-A4F342C2BF5E' \
  -derivedDataPath DerivedData/T07-example IPHONEOS_DEPLOYMENT_TARGET=15.0 build
```

## T10 · Bounded reconnect (2026-12-01 WIB)

The connection manager owns one retry counter and one active connection timer. It closes an invalidated socket before scheduling another attempt. The initial connection is separate from the five automatic retries. The delay sequence is 1, 2, 4, 8, and 16 seconds. The counter increments when the timer starts the attempt. A handshake leaves the counter intact, while exhausting all five retries moves the manager to `failed` with no work pending. Retry budget resets and the idle stability window are tracked in T14 and T15.

- UT-01 and UT-03 passed under virtual time. The suite also checked stale callbacks and timers, duplicate failure events, handshake without counter reset, and stopping during backoff. The package scheme reported 12 tests with zero failures on iPhone 17e Simulator, iOS 27.2.
- A temporary integration smoke with the Starscream candidate, GCD scheduler, and a controlled copy of the T04 echo server passed. The server dropped the first connection, then returned the matching frame on the second connection. The manager observed `connected → reconnecting(1) → connecting → connected`.
- The example build, SwiftLint strict, and SwiftFormat lint passed. Simulator build and test commands used the same destinations and local deployment overrides as T09. The iOS 12 deployment gate remains open.

## T11 · Message model, validation, and store (2026-12-01 WIB)

M3 was built from the M2 tooling branch. The store keeps one append-only history and references pending messages by their history indices. It validates text and the encoded JSON frame before appending. Blank input, text beyond 2,000 Swift characters or 16 KiB, frames beyond 64 KiB, and enqueue with 100 pending entries are rejected without modifying the store. Failed entries count toward capacity.

The `MiniChatSDK` scheme ran five tests with zero failures on iPhone 17e Simulator iOS 27.2 under Xcode 27.2. Four deterministic M3 tests covered exact Unicode round-trip, distinct UUIDs for repeated text, text/byte/frame boundaries, and queue capacity. The example consumer built successfully, and SwiftLint strict and SwiftFormat lint passed. The package tests used a local simulator deployment override of iOS 17, and the example used iOS 15. The iOS 12 deployment gate remains open.

## T12 · FIFO delivery and matching echo (2026-12-01 WIB)

M6 is based on the M5 connection branch with the M3 store branch merged as a prerequisite. The manager starts draining on handshake and sends only the queued head. A matching UUID and text on the current connection acknowledges the head in one store transaction. That transaction updates the outgoing record, removes it from pending, and appends one correlated incoming record before publishing the snapshot.

The package suite passed 19 XCTest cases on iPhone 17e Simulator iOS 27.2, including UT-02, UT-09, and synchronous echo reentrancy. The example consumer build, strict SwiftLint, and SwiftFormat lint passed. Local simulator builds used the T09 deployment overrides. The echo acknowledgement deadline remains part of T13.

## T13 · Echo acknowledgement deadline (2026-12-01 WIB)

Each outgoing head receives a 10-second ACK deadline before the write. Timeout or a write failure starts one recovery and requeues the same head at the front. A matching echo cancels its own deadline. Late write callbacks and timer callbacks are checked against the active connection generation, token, and message UUID. Starscream reports write completion without a per-write error, so socket errors and the ACK deadline cover failures on that adapter.

The package suite passed 22 XCTest cases on iPhone 17e Simulator iOS 27.2, including UT-04 and UT-08 coverage for stalled writes, missing and early echoes, stale callbacks, and retransmission in FIFO order. The example built both with the regular manifest and with the Starscream candidate enabled in a disposable checkout. Strict SwiftLint and SwiftFormat lint passed.

## T14 · Exhausted queue and manual retry (2026-12-01 WIB)

Exhaustion changes pending messages to failed in one store update. New valid messages also enter failed while capacity remains. Confirmed history, message IDs, and pending order are preserved. Manual Retry moves the manager to connecting, restores the pending queue to queued, resets the automatic budget, and starts one immediate attempt. Reentrant or repeated Retry calls in other states are ignored.

The package suite passed 23 XCTest cases on iPhone 17e Simulator iOS 27.2, including UT-06 and the duplicate Retry cases from UT-07. The test verified a fresh automatic retry after a failed manual attempt and FIFO delivery after recovery. The example build, strict SwiftLint, and SwiftFormat lint passed using the same local simulator settings as T09.

## T15 · Connection generation health (2026-12-01 WIB)

A current socket generation earns health proof and restores the retry budget after a matching echo or a continuous 10-second idle window. Accepted enqueue cancels the idle timer before publishing the store snapshot. Starting a write also invalidates any idle window. After an echo empties the queue, the manager registers a fresh window before publishing the acknowledgement snapshot. A timer callback must match the active generation and token, with no pending head or ACK deadline.

The package scheme passed 27 XCTest cases on iPhone 17e Simulator iOS 27.2. UT-05 and the applicable UT-07 cases verified early and late timer callbacks, duplicate handshake, cancelled idle-window replacement, reset after matching echo or full idle, and exhaustion during repeated handshakes and missing echoes. The example built successfully, and SwiftLint strict and SwiftFormat lint passed.

## T16 · Suspend and resume recovery (2026-12-01 WIB)

The manager saves why an active session was suspended before invalidating its transport and timers. In-flight delivery returns to the queue with the same UUID. Foreground consumes the saved reason once. A previously proven generation gets one immediate connection attempt, and its successor starts unproven. Interrupted attempts use the remaining automatic budget, while an unstarted retry resumes with its full original delay. An interrupted fifth retry enters failed on foreground and preserves the pending queue.

The package suite ran 34 XCTest cases with zero failures on iPhone 17e Simulator iOS 27.2. Seven lifecycle tests covered UT-12 and the manager-level termination portion of UT-07, including both fifth-attempt interruption cases, repeated lifecycle calls, and stop during suspension. Example build, SwiftLint strict, and SwiftFormat lint passed. UIKit notification and navigation integration remains in T23.

## T17 · Draft state and chat snapshots (2026-12-01 WIB)

M7 is based on M6 because the ViewModel depends on the store and delivery manager. It owns the draft, publishes immutable snapshots from canonical message history, and delegates connection intents and queue draining to the manager. Enqueue validates against the same rules that inform Send availability. Successful enqueue clears the draft before publishing; rejected input and full queues preserve it. An invalid reply appears in the snapshot as a nonfatal notice.

The M7 package suite passed 31 XCTest cases on iPhone 17e Simulator iOS 27.2, including four UT-10/ViewModel tests. The example built successfully and SwiftLint strict and SwiftFormat lint passed. The separate M11 lifecycle tests enter the combined graph with T18, which connects these snapshots to the UIKit screen.

## T18 · UIKit message bubbles (2026-12-01 WIB)

M8 is based on M7 with the T16 lifecycle prerequisite merged from M11. The SDK chat controller renders the immutable snapshot through a self-sizing table. Outgoing bubbles are trailing-aligned and carry delivery status. Incoming bubbles are leading-aligned with a subtle border, and reuse clears any previous status. The controller scrolls an initially populated list to the bottom and starts its injected session once on appearance.

The regular package suite passed 40 XCTest cases on iPhone 17e Simulator iOS 27.2, including cell sizing, reuse, and session start. The example build, strict SwiftLint, and SwiftFormat lint passed. The delivery regressions now compare decoded envelopes, so JSON property ordering does not affect the result.

A separate build with Starscream enabled verified that the facade creates independent graphs. A disposable iPhone 18 Pro UI harness populated drafts using fixture text and received real echoes from the T04 server, then verified navigation, both message directions, outgoing status, long word wrapping, and scrolling through reused rows. The implementation uses the regular configured graph when Starscream is available. Activation in the regular manifest remains tied to the T05 iOS 12 gate.

## T19 · Composer and send flow (2026-12-01 WIB)

The UIKit composer binds an internally scrolling multiline text view to the draft in `ChatViewModel`. Send follows validation and queue capacity across connection states. Rejected drafts remain editable with an inline reason, accepted drafts clear, and new outgoing rows request a scroll after layout. The composer follows docked keyboard overlap so Send stays available while typing. T20 covers scroll anchoring during keyboard and snapshot updates.

The regular package suite passed 40 XCTest cases, including UT-10. The example built successfully, and strict SwiftLint and SwiftFormat lint passed. The simulator commands used the same deployment overrides as T09.

A disposable example built with the Starscream candidate sent multiline text to the local T04 echo server on iPhone 18 Pro Simulator with iOS 27.2. A double tap produced one outgoing record and one matching echo. Retyping the message produced a second pair. An offline send from the middle of the history scrolled to the new queued bubble while the keyboard stayed open. Whitespace, character-limit, and queue-capacity checks preserved the rejected drafts. Activation of Starscream in the regular manifest still depends on T05.

## T20 · Keyboard layout and reading position (2026-12-01 WIB)

The composer moves by the keyboard's bottom overlap above the safe area. The controller uses the keyboard's animation and recalculates the overlap on rotation. Before a keyboard or message update, the table records whether its last row is within 80 pt of the viewport. Near the bottom, it follows the latest message. In history, it keeps the first visible row and its clipped height. New outgoing messages still move the list to the bottom.

The table caches row heights measured from the bubble's Auto Layout constraints. UIKit's estimated heights shifted the viewport after scrolling in the populated simulator test. Displayed cells and the sizing cell use the same explicit margins. The cache is invalidated when the list width, text size, or row content changes.

MT-03/04 passed in a disposable example on iPhone 18 Pro Simulator, iOS 27.2. The scenarios covered opening and dismissing the keyboard on an empty list, rotating with the keyboard visible on empty and populated lists, and preserving the reading position across keyboard and delayed echo updates. A local test server released matching WebSocket echoes on demand. No unsatisfiable constraint warnings were recorded. On iPad Pro Simulator, the floating keyboard left the composer at the bottom safe area. A physical keyboard and the iOS 12 runtime were not tested. The regular package suite passed 40 XCTest cases. The example build, strict SwiftLint, and SwiftFormat lint passed.

## T21 · Connection states and Retry (2026-12-01 WIB)

M10 starts from the M9 composer and scroll implementation. The status strip renders the session snapshot and keeps the automatic retry count visible during both backoff and handshake. Only a connected, empty chat shows the centered empty state. Retry appears in the failed state and forwards to the existing recovery manager, which preserves the pending IDs and order. An invalid reply shows one inline notice per connection. The notice clears after four seconds or a state change.

The regular package suite passed 41 XCTest cases, including UT-06/07 and notice expiry. The example build, strict SwiftLint, and SwiftFormat lint passed. The disposable Starscream example used a controlled local WebSocket server on iPhone 18 Pro Simulator, iOS 27.2. MT-01/05/06 verified the initial connection, the connected empty state, FIFO delivery of A/B/C after automatic recovery and manual Retry, and one connection after a double tap on Retry. The standard manifest still awaits the T05 iOS 12 verification before enabling Starscream.

## T22 · Accessibility and appearance (2026-12-01 WIB)

The table measures bubbles with the same Dynamic Type fonts it uses for display and refreshes cached heights when the content size category changes. At accessibility sizes, bubbles can use more of the available width. The composer keeps one line visible at the selected font size and uses the native text view to scroll longer drafts. When the keyboard is open in compact landscape, the status and validation move alongside the composer into a scrollable area. A successful Send dismisses the keyboard in that layout so the messages are visible again. Each message exposes one accessibility element with its direction and content. Outgoing messages also expose their delivery status as an accessibility value. Send and Retry retain their minimum 44 × 44 pt targets.

The contrast regression test covers normal text, message surfaces, composer text and placeholder, and success, warning, and error labels. The lowest measured text contrast was 4.95:1 in light mode and 6.38:1 in dark mode. The incoming bubble and composer resolve their border colors again after appearance changes. The iOS 12 code path uses the light palette. Xcode 27.2 rejected the iOS 12 deployment target for both simulator and generic device builds because its supported range starts at iOS 15. The iOS 12 runtime and an audible VoiceOver walkthrough on a physical device remain unverified.

The package suite passed 43 XCTest cases. The example built successfully, and strict SwiftLint and SwiftFormat lint passed. Five UI scenarios ran with the Starscream candidate on iOS 27.2 using the largest Dynamic Type setting. iPhone 17e ran in dark mode and iPad Pro 11-inch ran in light mode. The runs covered portrait and landscape, multiline sending, message accessibility labels and values, and the failed-state Retry target. The populated screen passed the description, hit-region, and text-clipping accessibility audits on both simulators.

### T22 device follow-up (2026-12-01 WIB)

A user walkthrough on iPhone 17 with iOS 27.2.1 and VoiceOver enabled confirmed the spoken Connected status, Message field, and Send control. The outgoing bubble read “Outgoing, Tes, Sent” and the incoming bubble read “Incoming, Tes”. Retry accessibility metadata and touch target were verified in the simulator. The iOS 12 deployment build passed separately. Runtime on iOS 12 remains untested. [Deployment evidence](ios12-build-evidence.md)

## T23 · UIKit session lifecycle (2026-12-01 WIB)

The existing M11 branch fast-forwarded to the completed M10 chat UI. A session starts on first appearance and observes background and foreground for its owning scene, with application notifications for hosts without a window scene. The lifecycle bridge forwards one suspend or resume per transition. The connection manager keeps its existing retry budget and pending message IDs across suspension.

The session stays active during temporary overlays and waits for the result of an interactive transition. A completed pop, dismiss, or containment removal stops the manager and detaches notifications and callbacks. Releasing the controller is a defensive fallback. The regular package suite passed 46 XCTest cases, including UT-07/12 and controller regression tests for repeated notifications, retained controllers, and teardown on deinit. The example build, strict SwiftLint, and SwiftFormat lint passed.

MT-08 passed in a disposable iPhone 18 Pro Simulator example on iOS 27.2 with the Starscream candidate. The navigation transition recorded both a cancelled edge swipe and a completed edge swipe. The original socket, history, and pending message survived the cancelled swipe and an overlay. A completed pop during reconnecting stopped further connection attempts, and reopening started an empty session. Dismissing a modal navigation wrapper closed its socket. After Home and foreground, the server observed one replacement connection and the same pending message ID, followed by one matching echo in the UI. The regular manifest still requires the T05 iOS 12 verification before Starscream is enabled.
