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
        try assertSent(session.first, messages: [first])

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
        try assertSent(session.retry, messages: [second])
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

    @MainActor
    func testStalledWriteTimesOutAndRetriesSameHeadBeforeFollowingMessage() throws {
        let session = try makeSession()
        let first = try session.store.enqueue("A")
        let second = try session.store.enqueue("B")
        let firstFrame = try frame(for: first)
        session.first.duringSend = { [scheduler = session.scheduler, store = session.store] _ in
            let active = scheduler.jobs.filter { !$0.cancelled && !$0.fired }
            XCTAssertEqual(active.map(\.deadline), [10])
            XCTAssertEqual(store.pendingHead?.kind, .outgoing(.sending))
        }

        session.manager.start()
        session.first.emit(.connected)
        let staleTransportEvent = try XCTUnwrap(session.first.onEvent)
        session.scheduler.advance(by: 9)
        try assertSent(session.first, messages: [first])
        XCTAssertEqual(session.manager.state, .connected)
        session.scheduler.advance(by: 1)

        XCTAssertEqual(session.manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(session.first.disconnectCount, 1)
        XCTAssertEqual(session.store.pendingMessages, [first, second])
        XCTAssertTrue(session.scheduler.jobs[1].cancelled)
        staleTransportEvent(.text(firstFrame))
        session.first.completeWrite(at: 0, with: .completed)
        session.scheduler.advance(by: 1)
        session.retry.emit(.connected)

        try assertSent(session.retry, messages: [first])
        staleTransportEvent(.text(firstFrame))
        session.first.completeWrite(at: 0, with: .failed)
        session.scheduler.fireCapturedJob(at: 1)
        try assertSent(session.retry, messages: [first])
        XCTAssertEqual(session.store.pendingHead?.id, first.id)

        session.retry.emit(.text(firstFrame))
        try assertSent(session.retry, messages: [first, second])
        XCTAssertEqual(session.store.pendingHead?.id, second.id)
        session.manager.stop()
        XCTAssertTrue(session.scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })
    }

    @MainActor
    func testEarlyEchoProtectsNextHeadFromLateCompletionAndCancelledDeadline() throws {
        let session = try makeSession()
        let first = try session.store.enqueue("A")
        let second = try session.store.enqueue("B")
        let firstFrame = try frame(for: first)
        session.manager.start()
        session.first.emit(.connected)
        session.scheduler.advance(by: 2)
        session.first.emit(.text(firstFrame))

        try assertSent(session.first, messages: [first, second])
        XCTAssertEqual(session.store.pendingHead?.id, second.id)
        let afterFirstEcho = session.store.history
        session.first.completeWrite(at: 0, with: .completed)
        session.first.completeWrite(at: 0, with: .failed)
        session.scheduler.fireCapturedJob(at: 1)
        session.first.emit(.text(firstFrame))
        session.first.completeWrite(at: 1, with: .completed)

        XCTAssertEqual(session.store.history, afterFirstEcho)
        XCTAssertEqual(session.store.pendingHead?.kind, .outgoing(.sending))
        session.scheduler.advance(by: 8)
        XCTAssertEqual(session.manager.state, .connected)
        session.scheduler.advance(by: 2)

        XCTAssertEqual(session.manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(session.store.pendingMessages, [second])
        XCTAssertEqual(session.first.disconnectCount, 1)
        session.manager.stop()
    }

    @MainActor
    func testWriteFailureStartsOneRecoveryAndRequeuesTheHead() throws {
        let session = try makeSession()
        let message = try session.store.enqueue("A")
        session.manager.start()
        session.first.emit(.connected)
        let staleTransportEvent = try XCTUnwrap(session.first.onEvent)

        session.first.completeWrite(at: 0, with: .failed)
        staleTransportEvent(.terminated(.error))
        session.scheduler.fireCapturedJob(at: 1)

        XCTAssertEqual(session.manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(session.first.disconnectCount, 1)
        XCTAssertEqual(session.store.pendingMessages, [message])
        let active = session.scheduler.jobs.filter { !$0.cancelled && !$0.fired }
        XCTAssertEqual(active.map(\.deadline), [1])
        session.manager.stop()
    }

    @MainActor
    private func assertSent(
        _ transport: MockTransport,
        messages: [ChatMessage],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let expected = messages.map { EchoEnvelope(id: $0.id, text: $0.text) }
        XCTAssertEqual(try transport.sentTexts.map(EchoEnvelope.decodeTextFrame), expected, file: file, line: line)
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
