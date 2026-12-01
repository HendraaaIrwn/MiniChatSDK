# MiniChatSDK

A UIKit chat screen for a WebSocket echo server, packaged for iOS 12 and later. The example app uses the SDK through Swift Package Manager.

## Run the example

The example was tested with Xcode 27.2, the iOS 27.2 Simulator, and Node.js 26.13.1 with npm. In the first terminal, clone the repo and start the local echo server.

```bash
git clone https://github.com/HendraaaIrwn/MiniChatSDK.git
cd MiniChatSDK
(cd Server && npm ci && npm start)
```

Keep the server running at `ws://127.0.0.1:8080`. In a second terminal at the repo root, list available simulators and replace `YOUR_SIMULATOR_UDID` with one of their IDs.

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

Open the simulator in Xcode's Device Hub and tap **Open Chat** with the prefilled endpoint.

1. Send a short or multiline message. The outgoing bubble appears on the right and shows **Sent** when the matching echo appears on the left.
2. Stop the server with Ctrl+C and send `A`, `B`, and `C` while offline. Restart the server with `(cd Server && npm start)` before retries are exhausted. The messages should arrive in the same order.
3. To try manual recovery, stop the server again and wait for **Connection lost**. Restart the server and tap **Retry** to resume the pending queue.

Run the XCTest suite in the same terminal. The suite uses a mock transport and does not require the server.

```bash
xcodebuild -scheme MiniChatSDK -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/Tests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
```

The overrides above apply to the Xcode 27.2 simulator commands. The package and example target iOS 12.0. Build and link passed on Xcode 15.4 with macOS Sonoma. Runtime on iOS 12 remains untested.

## Design decisions

### Integrate with UIKit

Add the `MiniChatSDK` Swift Package product to your host target. On the main actor, configure the endpoint and push or present the controller. Each controller captures the endpoint and owns an independent session. The host handles thrown configuration errors.

```swift
import MiniChatSDK
import UIKit

@MainActor
func openChat(at endpoint: URL, in navigationController: UINavigationController) throws {
    try MiniChat.configure(url: endpoint)
    let chat = try MiniChat.makeChatViewController()
    navigationController.pushViewController(chat, animated: true)
}
```

The [example app](Example/MiniChatExample/EndpointViewController.swift) shows how to pass an editable URL and present configuration errors.

### Architecture and delivery

```mermaid
flowchart LR
    A["UIKit controller"] -->|"User actions"| B["View model"]
    B -->|"Snapshots"| A
    B --> C["Message store"]
    B --> D["Connection manager"]
    D --> C
    D <-->|"WebSocket"| E["Local echo server"]
```

- **UIKit and MVVM.** The controller renders snapshots, sizes multiline bubbles, and adjusts the composer for the keyboard. The store owns history and pending messages. The connection manager owns transport, retry, and delivery. A mock transport and virtual time make the non-UI tests deterministic.
- **WebSocket compatibility.** Starscream 4.0.8 provides the WebSocket transport for iOS 12. The exact pin makes package resolution reproducible and can conflict with a host that requires an incompatible version. The local server echoes only to the sender.
- **Ordered delivery.** The in-memory outbox holds up to 100 pending messages and sends one at a time in FIFO order. A matching echo is required to mark a message **Sent**. If the connection drops, the pending head keeps its UUID and is sent first after reconnect.
- **Bounded recovery.** Handshake and echo acknowledgement each have a 10-second deadline. Automatic retries wait 1, 2, 4, 8, then 16 seconds before giving up. A confirmed echo, 10 seconds of connected idle time with an empty outbox, or manual Retry resets the budget. Backgrounding suspends the socket and keeps the outbox in memory. Closing the session discards it.

## With more time

1. Run the UI, echo, and reconnect flows on a physical iOS 12 device.
2. Persist the outbox so queued messages survive app termination.
3. Add a heartbeat so silent connection loss is detected while the chat is idle.
4. Deduplicate messages on the server by UUID so a retry after a lost echo can be handled safely.
