@testable import MiniChatSDK
import XCTest

final class ConnectionManagerDeliveryTests: XCTestCase {
    @MainActor
    func testOfflineQueueDrainsInFIFOOrder() throws {
        let session = try makeSession()
        let messages = try ["A", "B", "C"].map { try session.store.enqueue($0) }
        var snapshots: [[ChatMessage]] = []
        session.store.onChange = { snapshots.append($0) }

        session.manager.start()
        session.manager.drainIfPossible()
        XCTAssertTrue(session.first.sentTexts.isEmpty)
        XCTAssertEqual(session.store.pendingMessages, messages)

        session.first.emit(.connected)
        for (index, message) in messages.enumerated() {
            session.manager.drainIfPossible()
            XCTAssertEqual(try session.first.sentTexts.map(EchoEnvelope.decodeTextFrame).map(\.id),
                           Array(messages.prefix(index + 1)).map(\.id))
            XCTAssertEqual(session.store.pendingHead?.kind, .outgoing(.sending))
            let snapshotCount = snapshots.count
            try session.first.emit(.text(frame(for: message)))

            let acknowledged = try XCTUnwrap(snapshots.dropFirst(snapshotCount).first)
            XCTAssertEqual(acknowledged[index].kind, .outgoing(.sent))
            let incoming = try XCTUnwrap(acknowledged.last)
            XCTAssertNotEqual(incoming.id, message.id)
            XCTAssertEqual(incoming.kind, .incoming(relatedOutgoingID: message.id))
            XCTAssertEqual(incoming.text, message.text)
            XCTAssertEqual(snapshots.count - snapshotCount, index == messages.count - 1 ? 1 : 2)
        }
        XCTAssertTrue(session.store.pendingMessages.isEmpty)
        XCTAssertEqual(session.store.history.count, 6)
        session.manager.stop()
    }

    @MainActor
    func testInvalidDuplicateAndStaleEchoesDoNotAcknowledgeAnotherHead() throws {
        let session = try makeSession()
        let first = try session.store.enqueue("A")
        let second = try session.store.enqueue("B")
        let firstFrame = try frame(for: first)
        let secondFrame = try frame(for: second)
        var invalidCount = 0
        session.manager.onInvalidFrame = { invalidCount += 1 }

        session.manager.start()
        session.first.emit(.connected)
        let original = try XCTUnwrap(session.first.onEvent)
        let inFlight = session.store.history
        let foreignFrame = try EchoEnvelope(id: UUID(), text: first.text).encodeTextFrame()
        let mismatchedFrame = try EchoEnvelope(id: first.id, text: "wrong").encodeTextFrame()
        session.first.emit(.invalidFrame)
        let invalidFrames = [
            "malformed", String(repeating: "x", count: 64 * 1024 + 1), foreignFrame, mismatchedFrame, secondFrame
        ]
        for frame in invalidFrames {
            session.first.emit(.text(frame))
        }
        XCTAssertEqual(invalidCount, 6)
        XCTAssertEqual(session.store.history, inFlight)
        XCTAssertEqual(session.first.sentTexts, [firstFrame])

        session.first.emit(.text(firstFrame))
        let afterAck = session.store.history
        session.first.emit(.text(firstFrame))
        XCTAssertEqual(session.store.history, afterAck)
        XCTAssertEqual(invalidCount, 6)

        session.first.emit(.terminated(.error))
        XCTAssertEqual(session.store.pendingHead?.id, second.id)
        XCTAssertEqual(session.store.pendingHead?.kind, .outgoing(.queued))
        session.scheduler.advance(by: 1)
        session.retry.emit(.connected)
        original(.text(secondFrame))
        XCTAssertEqual(session.retry.sentTexts, [secondFrame])
        XCTAssertEqual(session.store.pendingHead?.kind, .outgoing(.sending))
        XCTAssertEqual(session.store.history.count, 3)

        session.retry.emit(.text(secondFrame))
        XCTAssertTrue(session.store.pendingMessages.isEmpty)
        XCTAssertEqual(session.store.history.count, 4)
        session.manager.stop()
    }

    @MainActor
    func testSynchronousEchoCannotDrainTheSameHeadTwice() throws {
        let session = try makeSession()
        let messages = try ["A", "B", "C"].map { try session.store.enqueue($0) }
        let transport = session.first
        transport.duringSend = { [weak transport] frame in transport?.emit(.text(frame)) }

        session.manager.start()
        transport.emit(.connected)

        XCTAssertEqual(try transport.sentTexts.map(EchoEnvelope.decodeTextFrame).map(\.id), messages.map(\.id))
        XCTAssertTrue(session.store.pendingMessages.isEmpty)
        XCTAssertEqual(session.store.history.count, 6)
        session.manager.stop()
    }

    private func frame(for message: ChatMessage) throws -> String {
        try EchoEnvelope(id: message.id, text: message.text).encodeTextFrame()
    }

    @MainActor
    private func makeSession() throws -> DeliverySession {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let scheduler = FakeScheduler()
        let store = MessageStore()
        let first = MockTransport()
        let retry = MockTransport()
        var transports = [first, retry]
        let manager = ConnectionManager(url: url, makeTransport: { _ in transports.removeFirst() },
                                        scheduler: scheduler, store: store)
        return DeliverySession(manager: manager, store: store, first: first, retry: retry, scheduler: scheduler)
    }
}

private struct DeliverySession {
    let manager: ConnectionManager
    let store: MessageStore
    let first: MockTransport
    let retry: MockTransport
    let scheduler: FakeScheduler
}
