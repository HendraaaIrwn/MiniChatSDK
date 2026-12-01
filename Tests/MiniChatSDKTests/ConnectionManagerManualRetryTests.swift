@testable import MiniChatSDK
import XCTest

final class ConnectionManagerManualRetryTests: XCTestCase {
    @MainActor
    func testExhaustionAndManualRetryPreservePendingOrderAndStartOneAttempt() throws {
        let scheduler = FakeScheduler()
        let store = MessageStore()
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        var transports: [MockTransport] = []
        let manager = ConnectionManager(url: url, makeTransport: { _ in
            let transport = MockTransport()
            transports.append(transport)
            return transport
        }, scheduler: scheduler, store: store)
        let delivered = try store.enqueue("confirmed")
        let first = try store.enqueue("A")
        let second = try store.enqueue("B")
        let lastAutomatic = try startLastAutomaticAttempt(manager, scheduler: scheduler, delivered: delivered) {
            transports
        }
        lastAutomatic.emit(.connected)
        var exhaustionSnapshots: [[ChatMessage]] = []
        store.onChange = { exhaustionSnapshots.append($0) }
        lastAutomatic.emit(.terminated(.error))

        XCTAssertEqual(manager.state, .failed)
        XCTAssertEqual(exhaustionSnapshots.count, 1)
        XCTAssertEqual(store.history.first?.kind, .outgoing(.sent))
        XCTAssertEqual(store.pendingMessages.map(\.id), [first.id, second.id])
        XCTAssertTrue(store.pendingMessages.allSatisfy { $0.kind == .outgoing(.failed) })

        let last = try store.enqueue("C")
        XCTAssertEqual(last.kind, .outgoing(.failed))
        manager.drainIfPossible()
        scheduler.advance(by: 60)
        XCTAssertEqual(transports.count, 6)

        store.onChange = { [weak manager] _ in manager?.retry() }
        manager.retry()
        manager.retry()
        XCTAssertEqual(manager.state, .connecting)
        XCTAssertEqual(transports.count, 7)
        XCTAssertEqual(store.pendingMessages.map(\.id), [first.id, second.id, last.id])
        XCTAssertTrue(store.pendingMessages.allSatisfy { $0.kind == .outgoing(.queued) })
        let manual = try XCTUnwrap(transports.last)
        XCTAssertEqual(manual.connectCount, 1)
        XCTAssertTrue(manual.sentTexts.isEmpty)

        manual.emit(.terminated(.error))
        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        scheduler.advance(by: 1)
        let recovered = try XCTUnwrap(transports.last)
        recovered.emit(.connected)
        manager.retry()
        XCTAssertEqual(transports.count, 8)

        try assertFIFO([first, second, last], transport: recovered)

        XCTAssertTrue(store.pendingMessages.isEmpty)
        XCTAssertEqual(store.history.first?.kind, .outgoing(.sent))
        manager.stop()
    }

    @MainActor
    private func startLastAutomaticAttempt(
        _ manager: ConnectionManager,
        scheduler: FakeScheduler,
        delivered: ChatMessage,
        transports: () -> [MockTransport]
    ) throws -> MockTransport {
        manager.retry()
        XCTAssertTrue(transports().isEmpty)
        manager.start()
        let initial = try XCTUnwrap(transports().first)
        initial.emit(.connected)
        try initial.emit(.text(frame(for: delivered)))
        initial.emit(.terminated(.error))

        for (index, delay) in [1.0, 2, 4, 8, 16].enumerated() {
            XCTAssertEqual(manager.state, .reconnecting(attempt: index + 1))
            manager.retry()
            XCTAssertEqual(transports().count, index + 1)
            scheduler.advance(by: delay)
            if index < 4 {
                try XCTUnwrap(transports().last).emit(.terminated(.error))
            }
        }
        return try XCTUnwrap(transports().last)
    }

    @MainActor
    private func assertFIFO(_ messages: [ChatMessage], transport: MockTransport) throws {
        for (index, message) in messages.enumerated() {
            let frames = try transport.sentTexts.map(EchoEnvelope.decodeTextFrame)
            XCTAssertEqual(frames.count, index + 1)
            XCTAssertEqual(frames.last?.id, message.id)
            try transport.emit(.text(frame(for: message)))
        }
    }

    private func frame(for message: ChatMessage) throws -> String {
        try EchoEnvelope(id: message.id, text: message.text).encodeTextFrame()
    }
}
