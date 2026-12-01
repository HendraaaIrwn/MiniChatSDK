# MiniChatSDK

A UIKit chat SDK for iOS 12 and later, with a runnable example and a local WebSocket echo server. The demo shows messages queued while offline and delivered in order when the connection returns.

## Run the example

The example was tested with Xcode 27.2, the iOS 27.2 Simulator, and Node.js 26.13.1 with npm. In the first terminal, clone the repo and start the local echo server. Leave it running while you build the app.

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
3. To try manual recovery, stop the server again, send `D`, and wait for **Connection lost**. The five backoff delays total 31 seconds, plus connection time. Restart the server and tap **Retry**. `D` should change from **Failed** to **Sent**.

Run XCTest in the same terminal with the same simulator ID. All 47 tests passed in the clean-clone run. The core tests cover connection state, retry exhaustion, and FIFO delivery using a mock transport and virtual time.

```bash
xcodebuild -scheme MiniChatSDK -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/Tests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
```

The overrides above apply to the Xcode 27.2 simulator commands. The package and example target iOS 12.0. Build and link passed on Xcode 15.4 with macOS Sonoma. Runtime on iOS 12 remains untested.

## Design decisions

### Integrate with UIKit

Add the [repository](https://github.com/HendraaaIrwn/MiniChatSDK) as a Swift package in Xcode and select the `MiniChatSDK` product for your app target. On the main actor, configure the endpoint and push or present the returned controller. Each controller captures the endpoint and owns an independent session. The host handles thrown configuration errors.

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

- **UIKit and MVVM.** UIKit gives the host a `UIViewController` it can push or present and supports the iOS 12 target. Keeping retry and queue logic out of the controller lets XCTest exercise it without UIKit. The view model publishes snapshots, the store holds history and pending messages, and the connection manager drives delivery.
- **Starscream and a local echo server.** Foundation's `URLSessionWebSocketTask` starts at iOS 13. Starscream 4.0.8 gives the SDK one WebSocket implementation for its full deployment range. An exact pin makes builds reproducible, at the cost of potential conflicts with a host's dependency version. The local server makes outages easy to reproduce with Ctrl+C and restart. Its sender-only echo keeps the demo focused on delivery and recovery within one session.
- **One message in flight.** Concurrent sends would require tracking multiple pending acknowledgements and reordering responses. The SDK takes one head at a time from a FIFO outbox of up to 100 pending messages. It marks the head **Sent** only after a matching echo. A reconnect sends that same head with the original UUID. One in-flight message limits throughput and makes delivery order predictable.
- **In-memory storage and bounded retry.** The outbox belongs to one chat session, so it needs no database or migrations. It survives temporary disconnects and backgrounding. Closing the session or terminating the process discards it. Handshake and echo acknowledgement each have a 10-second deadline. Automatic retry is capped at five attempts with delays of 1, 2, 4, 8, and 16 seconds. A matching echo, ten seconds connected with an empty outbox, or manual Retry restores the budget.

## With more time

1. **Verify the oldest supported iOS.** Run launch, keyboard, echo, and reconnect checks on a physical iOS 12 device to validate what the deployment build established at compile time.
2. **Persist the outbox.** Save each pending message's UUID and order so the app can resume delivery after a relaunch.
3. **Add server-side idempotency.** Use the same message UUID to recognize retries after a lost echo and avoid processing the same message twice.
4. **Detect silent connection loss.** Add a heartbeat with a missed-pong deadline so the UI can recover while the chat is idle.
