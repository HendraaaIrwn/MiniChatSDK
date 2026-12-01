# MiniChatSDK

A UIKit chat SDK for iOS 12 and later, with a runnable example and a local WebSocket echo server. The demo shows messages queued while offline and delivered in order when the connection returns.

## Run the example

### Demo preview

| Before Retry | After Retry |
| :---: | :---: |
| <img src="docs/images/retry-needed.png" alt="MiniChat shows Connection lost and Retry. I found a table and Meet me upstairs are marked Failed." width="226"> | <img src="docs/images/retry-recovered.png" alt="MiniChat shows Connected. I found a table and Meet me upstairs are marked Sent, with their echoes on the left in order." width="226"> |

Captured during the example's live echo demo on iPhone 18 Pro Simulator.

### Start the server and build the app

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

### Try online and offline delivery

Open the booted simulator in Xcode's Device Hub and tap **Open Chat** with the prefilled endpoint. The example uses loopback, so the server and simulator should run on the same Mac.

| Try | Expected result |
| --- | --- |
| Send `Are you here yet?` after **Connected** appears, then try a multiline reply. | The outgoing bubble appears on the right. A matching echo appears on the left and the outgoing message becomes **Sent**. |
| Stop the server with Ctrl+C. Send `I just arrived.`, `I am in the lobby.`, and `Near the front desk.` while offline, then run `(cd Server && npm start)` before retries are exhausted. | Messages show **Queued** while offline. After reconnect, their echoes arrive in the same order. |
| Stop the server again. Send `I found a table.` followed by `Meet me upstairs.` while offline. Wait for **Connection lost**, restart the server, and tap **Retry**. | Both messages show **Failed** when retries run out. Retry sends them with their original IDs and the matching echoes change them to **Sent**. |

If the example stays in **Connecting**, check that the server is listening on port 8080 and that the endpoint is `ws://127.0.0.1:8080`.

### Run the tests

Run XCTest in the same terminal with the same simulator ID. The suite uses a mock transport and virtual time, so the echo server can stay off.

```bash
xcodebuild -scheme MiniChatSDK -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" \
  -derivedDataPath DerivedData/Tests IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  -parallel-testing-enabled NO test
```

All 47 tests passed in the clean-clone run. The core cases cover [connection state and retry exhaustion](Tests/MiniChatSDKTests/ConnectionManagerTests.swift) and [offline FIFO delivery](Tests/MiniChatSDKTests/ConnectionManagerDeliveryTests.swift).

### Check the iOS 12 target

The simulator overrides are for the Xcode 27.2 commands above. The package and example still target iOS 12.0. Build and link passed on Xcode 15.4 with macOS Sonoma using the checked-in target. Select Xcode 15.4 and run the deployment build.

```bash
xcodebuild -project Example/MiniChatExample.xcodeproj -scheme MiniChatExample \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

Runtime on iOS 12 remains untested.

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

- **UIKit with a separate connection manager.** A `UIViewController` fits an existing UIKit navigation stack and supports iOS 12. Putting retry and delivery in the controller would couple those tests to UIKit. Here the view model publishes snapshots, the store owns history and pending messages, and the connection manager can use injected transport and timing.
- **One transport across supported iOS versions.** Foundation's `URLSessionWebSocketTask` starts at iOS 13. Starscream 4.0.8 gives the SDK a single adapter across its deployment range. An exact pin makes builds reproducible and may conflict with an incompatible dependency version in the host app.
- **A local echo server for the demo.** A public endpoint is easy to connect to. The local server gives the reviewer control over outages for repeatable recovery tests. It echoes only to the sender and exercises delivery within a single session.
- **One message in flight.** Concurrent sends would require tracking multiple acknowledgements and potentially reordering responses. A single pending head keeps delivery predictable at the cost of throughput. The outbox holds up to 100 pending messages and rejects a new send when it is full, preserving the draft and existing queue.
- **Session-scoped storage.** An in-memory outbox keeps this SDK free of database setup and migrations. Messages survive temporary disconnects and backgrounding. Closing the chat or terminating the process discards the queue.

### What happens when delivery fails

The client sends a JSON envelope with a UUID and text. The local server echoes the envelope to the same client.

```json
{"id":"cd4aafe1-43bd-4a19-9578-b58edcc09d70","text":"Are you here yet?"}
```

```mermaid
sequenceDiagram
    participant UI as Chat UI
    participant Queue as Outbox
    participant SDK as Connection manager
    participant Server as Echo server

    UI->>Queue: Send while offline
    Queue-->>UI: Show Queued
    alt Server returns within the retry budget
        SDK->>Server: Reconnect
    else Retry budget exhausted
        SDK->>Queue: Mark pending messages Failed
        UI->>SDK: Tap Retry after server restarts
        SDK->>Queue: Restore pending order
        SDK->>Server: Reconnect manually
    end
    SDK->>Queue: Take the oldest pending message
    Queue-->>UI: Show Sending
    SDK->>Server: Send text with the original UUID
    Server-->>SDK: Echo the UUID and text
    SDK->>Queue: Mark Sent and advance after a match
    Queue-->>UI: Show Sent and incoming echo
```

An echo must match the head's UUID and text on the active connection. If the socket drops or the echo deadline expires, the SDK keeps the head and its UUID for the next attempt.

Connection and echo acknowledgement each have a 10-second deadline. Automatic retry waits 1, 2, 4, 8, then 16 seconds. The budget resets after a matching echo, ten connected seconds with an empty outbox, or manual Retry. A socket write completing only indicates a local transport event. A lost echo can cause the same UUID to reach the server again.

## With more time

1. **Verify iOS 12 on hardware.** Check launch, keyboard avoidance, and WebSocket recovery after stopping the server and backgrounding the app. The compiler verifies the target, while a device can reveal runtime or lifecycle issues.
2. **Persist the outbox.** Store each pending message's UUID, position, and status. Test a relaunch with an unacknowledged head to confirm it resumes first with the same ID.
3. **Add server-side idempotency.** Store the result for each accepted UUID. Test by dropping the first echo and resending the same message. The client should receive an acknowledgement and the server should process the message once.
4. **Detect silent connection loss.** Add heartbeat and a missed-pong deadline. Test with a peer that stops responding while the chat is idle and confirm the SDK reconnects within the retry budget.
