# MiniChatSDK

A UIKit chat screen for a WebSocket echo server, packaged for iOS 12 and later. The example app uses the SDK through Swift Package Manager.

## Run the example

Use Xcode 27.2 with an iOS simulator installed and Node.js with npm. In the first terminal, clone the repo and start the local echo server.

```bash
git clone https://github.com/HendraaaIrwn/MiniChatSDK.git
cd MiniChatSDK
(cd Server && npm ci && npm start)
```

In a second terminal at the repo root, list available simulators and replace `YOUR_SIMULATOR_UDID` with one of their IDs.

```bash
xcrun simctl list devices available
SIMULATOR_UDID=YOUR_SIMULATOR_UDID
xcrun simctl bootstatus "$SIMULATOR_UDID" -b

xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/Demo IPHONEOS_DEPLOYMENT_TARGET=15.0 build

xcrun simctl install "$SIMULATOR_UDID" \
  DerivedData/Demo/Build/Products/Debug-iphonesimulator/MiniChatExample.app
xcrun simctl launch "$SIMULATOR_UDID" org.minichat.sdk.example
```

Open the simulator in Xcode's Device Hub, tap **Open Chat**, and send a message to `ws://127.0.0.1:8080` using the prefilled endpoint. The outgoing bubble shows **Sent** when its echo arrives. To try offline delivery, stop the server with Ctrl+C, queue a few messages, and restart it. If automatic retries are exhausted, tap **Retry** after restarting.

Run the XCTest suite in the same terminal. The suite uses a mock transport and does not require the server.

```bash
xcodebuild -scheme MiniChatSDK -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/Tests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
```

The overrides above apply to the Xcode 27.2 simulator commands. The package and example target iOS 12.0. Build and link passed on Xcode 15.4 with macOS Sonoma. Runtime on iOS 12 remains untested.

## Design decisions

- **Small public API.** Call `MiniChat.configure(url:)` and `MiniChat.makeChatViewController()` on the main actor, then push or present the returned controller. Each controller gets an independent session. [Example integration](Example/MiniChatExample/EndpointViewController.swift)
- **UIKit and MVVM.** UIKit renders snapshots from the view model. The store owns message history and pending messages. An injectable transport and scheduler let XCTest exercise delivery and reconnect without a network.
- **WebSocket compatibility.** Starscream 4.0.8 provides a WebSocket engine for iOS 12. The local Node.js server echoes messages to the sender for repeatable demos.
- **Ordered delivery.** The in-memory outbox sends one message at a time in FIFO order. A matching echo marks it **Sent**. Automatic reconnect waits 1, 2, 4, 8, then 16 seconds. Manual Retry preserves pending messages and their IDs. Closing the session discards the outbox.

## With more time

- Run the UI, WebSocket, and reconnect flow on a physical iOS 12 device.
- Persist the outbox so queued messages survive app termination.
- Add a heartbeat to detect silent connection loss and server-side deduplication to handle retries safely.
