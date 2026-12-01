@testable import MiniChatSDK

@MainActor
final class MockTransport: WebSocketTransport {
    var onEvent: ((WebSocketTransportEvent) -> Void)?
    var duringSend: ((String) -> Void)?
    var duringConnect: (() -> Void)?
    var duringDisconnect: (() -> Void)?

    private(set) var connectCount = 0
    private(set) var sentTexts: [String] = []
    private(set) var disconnectCount = 0

    func connect() {
        connectCount += 1
        duringConnect?()
    }

    func send(text: String) {
        sentTexts.append(text)
        duringSend?(text)
    }

    func disconnect() {
        disconnectCount += 1
        duringDisconnect?()
    }

    func emit(_ event: WebSocketTransportEvent) {
        onEvent?(event)
    }
}
