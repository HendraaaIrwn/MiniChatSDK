@testable import MiniChatSDK
import XCTest

final class ConnectionManagerRecoveryTests: XCTestCase {
    @MainActor
    func testOnlyFullIdleWindowProvesHealthAndRestoresRetryBudget() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        try session.socket().emit(.terminated(.error))
        scheduler.advance(by: 1)
        let socket = try session.socket()
        socket.emit(.connected)
        let timerCount = scheduler.jobs.count
        socket.emit(.connected)

        XCTAssertEqual(scheduler.jobs.count, timerCount)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        scheduler.advance(by: 9)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        scheduler.advance(by: 1)
        XCTAssertTrue(manager.isGenerationProvenHealthy)

        socket.emit(.terminated(.error))
        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        manager.stop()
    }

    @MainActor
    func testCancelledIdleTimerCannotProveHealthOrConsumeReplacement() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        let store = session.store
        manager.start()
        try session.socket().emit(.terminated(.error))
        scheduler.advance(by: 1)
        let socket = try session.socket()
        socket.emit(.connected)
        let cancelledIdleIndex = scheduler.jobs.count - 1
        scheduler.advance(by: 9)

        let queued = try store.enqueue("pending")
        XCTAssertTrue(scheduler.jobs[cancelledIdleIndex].cancelled)
        scheduler.fireCapturedJob(at: cancelledIdleIndex)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        manager.drainIfPossible()
        scheduler.advance(by: 1)
        scheduler.fireCapturedJob(at: cancelledIdleIndex)
        XCTAssertFalse(manager.isGenerationProvenHealthy)

        var proofAtPublication: Bool?
        store.onChange = { [weak manager] _ in proofAtPublication = manager?.isGenerationProvenHealthy }
        try socket.emit(.text(EchoEnvelope(id: queued.id, text: queued.text).encodeTextFrame()))
        XCTAssertEqual(proofAtPublication, true)
        XCTAssertTrue(manager.isGenerationProvenHealthy)
        let replacementIndex = scheduler.jobs.count - 1
        XCTAssertNotEqual(replacementIndex, cancelledIdleIndex)
        XCTAssertEqual(scheduler.jobs[replacementIndex].deadline, 21)
        scheduler.fireCapturedJob(at: cancelledIdleIndex)
        XCTAssertFalse(scheduler.jobs[replacementIndex].cancelled)

        socket.emit(.terminated(.error))
        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        XCTAssertTrue(scheduler.jobs[replacementIndex].cancelled)
        scheduler.advance(by: 1)
        try session.socket().emit(.connected)
        scheduler.fireCapturedJob(at: replacementIndex)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        manager.stop()
    }

    @MainActor
    func testImmediateHandshakeFlappingStillExhaustsRetryBudget() throws {
        let session = try makeSession()
        try exhaust(session) { $0.emit(.terminated(.error)) }
        XCTAssertTrue(session.sockets().allSatisfy(\.sentTexts.isEmpty))
    }

    @MainActor
    func testHandshakeWithoutMatchingEchoStillExhaustsRetryBudget() throws {
        let session = try makeSession()
        let message = try session.store.enqueue("no echo")
        try exhaust(session) { _ in session.scheduler.advance(by: 10) }

        XCTAssertEqual(session.store.pendingHead?.id, message.id)
        XCTAssertEqual(session.store.pendingHead?.kind, .outgoing(.failed))
        let sentIDs = try session.sockets().flatMap(\.sentTexts).map(EchoEnvelope.decodeTextFrame).map(\.id)
        XCTAssertEqual(sentIDs, Array(repeating: message.id, count: 6))
    }

    @MainActor
    private func exhaust(_ session: RecoverySession, fail: (MockTransport) -> Void) throws {
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        for (index, delay) in [1.0, 2, 4, 8, 16].enumerated() {
            let socket = try session.socket()
            socket.emit(.connected)
            XCTAssertFalse(manager.isGenerationProvenHealthy)
            fail(socket)
            XCTAssertEqual(manager.state, .reconnecting(attempt: index + 1))
            scheduler.advance(by: delay)
        }

        let last = try session.socket()
        last.emit(.connected)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        fail(last)
        scheduler.advance(by: 60)

        XCTAssertEqual(manager.state, .failed)
        XCTAssertEqual(session.sockets().count, 6)
        XCTAssertTrue(scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })
    }

    @MainActor
    private func makeSession() throws -> RecoverySession {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let scheduler = FakeScheduler()
        let store = MessageStore()
        var transports: [MockTransport] = []
        let manager = ConnectionManager(url: url, makeTransport: { _ in
            let socket = MockTransport()
            transports.append(socket)
            return socket
        }, scheduler: scheduler, store: store)
        return RecoverySession(manager: manager, store: store, scheduler: scheduler, sockets: { transports })
    }
}

@MainActor
private struct RecoverySession {
    let manager: ConnectionManager
    let store: MessageStore
    let scheduler: FakeScheduler
    let sockets: () -> [MockTransport]

    func socket() throws -> MockTransport {
        try XCTUnwrap(sockets().last)
    }
}
