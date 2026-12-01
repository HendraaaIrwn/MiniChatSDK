@testable import MiniChatSDK
import XCTest

final class ConnectionManagerTests: XCTestCase {
    @MainActor
    func testConnectionWaitsForHandshakeAndIgnoresDuplicate() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        var states: [ConnectionState] = []
        manager.onStateChange = { states.append($0) }

        XCTAssertEqual(manager.state, .idle)
        manager.start()
        manager.start()
        XCTAssertEqual(manager.state, .connecting)
        XCTAssertEqual(transport.connectCount, 1)
        XCTAssertEqual(scheduler.jobs.map(\.deadline), [10])

        transport.emit(.text("early frame"))
        XCTAssertEqual(manager.state, .connecting)
        transport.emit(.connected)
        transport.emit(.connected)
        scheduler.fireCapturedJob(at: 0)
        scheduler.advance(by: 10)

        XCTAssertEqual(states, [.connecting, .connected])
        XCTAssertTrue(scheduler.jobs[0].cancelled)
        XCTAssertEqual(transport.disconnectCount, 0)
        XCTAssertTrue(transport.sentTexts.isEmpty)
        manager.stop()
    }

    @MainActor
    func testDeadlineIsRegisteredBeforeReentrantHandshake() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        var states: [ConnectionState] = []
        manager.onStateChange = { states.append($0) }
        transport.duringConnect = { [weak transport] in
            XCTAssertEqual(scheduler.jobs.map(\.deadline), [10])
            transport?.emit(.connected)
        }

        manager.start()

        XCTAssertEqual(states, [.connecting, .connected])
        XCTAssertTrue(scheduler.jobs[0].cancelled)
        manager.stop()
    }

    @MainActor
    func testConnectTimeoutClosesAttemptAndRejectsLateHandshake() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        var states: [ConnectionState] = []
        manager.onStateChange = { states.append($0) }
        manager.start()
        let staleCallback = try XCTUnwrap(transport.onEvent)
        transport.duringDisconnect = {
            staleCallback(.connected)
        }

        scheduler.advance(by: 9)
        XCTAssertEqual(manager.state, .connecting)
        XCTAssertEqual(transport.disconnectCount, 0)
        scheduler.advance(by: 1)
        staleCallback(.connected)
        staleCallback(.terminated(.error))
        scheduler.fireCapturedJob(at: 0)

        XCTAssertEqual(states, [.connecting, .reconnecting(attempt: 1)])
        XCTAssertNil(transport.onEvent)
        XCTAssertTrue(scheduler.jobs[0].cancelled)
        XCTAssertEqual(transport.connectCount, 1)
        XCTAssertEqual(transport.disconnectCount, 1)
    }

    @MainActor
    func testUnexpectedTerminationIsHandledOnce() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        var states: [ConnectionState] = []
        manager.onStateChange = { states.append($0) }
        manager.start()
        transport.emit(.connected)
        let staleCallback = try XCTUnwrap(transport.onEvent)

        staleCallback(.terminated(.error))
        staleCallback(.terminated(.closed(code: 1000)))

        XCTAssertEqual(states, [.connecting, .connected, .reconnecting(attempt: 1)])
        XCTAssertEqual(scheduler.jobs.filter { !$0.cancelled && !$0.fired }.map(\.deadline), [1])
        XCTAssertEqual(session.transports.count, 1)
        XCTAssertEqual(transport.disconnectCount, 1)
        XCTAssertTrue(scheduler.jobs[0].cancelled)
    }

    @MainActor
    func testStopInvalidatesDeadlineAndTransportCallbacks() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        var states: [ConnectionState] = []
        manager.onStateChange = { states.append($0) }
        manager.start()
        let staleCallback = try XCTUnwrap(transport.onEvent)

        manager.stop()
        manager.stop()
        manager.start()
        scheduler.fireCapturedJob(at: 0)
        staleCallback(.connected)

        XCTAssertEqual(states, [.connecting, .idle])
        XCTAssertNil(transport.onEvent)
        XCTAssertTrue(scheduler.jobs[0].cancelled)
        XCTAssertEqual(transport.connectCount, 1)
        XCTAssertEqual(transport.disconnectCount, 1)
    }

    @MainActor
    func testReentrantStopPreventsConnect() throws {
        let session = try makeSession()
        let manager = session.manager
        let transport = session.transport
        let scheduler = session.scheduler
        manager.onStateChange = { [weak manager] state in
            if state == .connecting {
                manager?.stop()
            }
        }

        manager.start()

        XCTAssertEqual(manager.state, .idle)
        XCTAssertEqual(transport.connectCount, 0)
        XCTAssertEqual(transport.disconnectCount, 1)
        XCTAssertTrue(scheduler.jobs[0].cancelled)
    }

    @MainActor
    func testReleaseCancelsDeadlineAndDisconnects() throws {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let transport = MockTransport()
        let scheduler = FakeScheduler()
        let disconnected = expectation(description: "released session disconnects")
        transport.duringDisconnect = { disconnected.fulfill() }
        var manager: ConnectionManager? = ConnectionManager(
            url: url,
            makeTransport: { _ in transport },
            scheduler: scheduler,
            store: MessageStore()
        )
        let isReleased = { [weak manager] in manager == nil }

        manager?.start()
        manager = nil

        XCTAssertTrue(isReleased())
        wait(for: [disconnected], timeout: 1)
        XCTAssertTrue(scheduler.jobs[0].cancelled)
        XCTAssertNil(transport.onEvent)
        XCTAssertEqual(transport.disconnectCount, 1)
    }

    @MainActor
    func testReconnectStopsAfterMaximumAttempts() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        session.transport.emit(.terminated(.error))

        var elapsed: TimeInterval = 0
        for (index, delay) in [1.0, 2, 4, 8, 16].enumerated() {
            XCTAssertEqual(manager.state, .reconnecting(attempt: index + 1))
            let pending = scheduler.jobs.filter { !$0.cancelled && !$0.fired }
            XCTAssertEqual(pending.map(\.deadline), [elapsed + delay])
            let backoffIndex = scheduler.jobs.count - 1

            scheduler.advance(by: delay - 0.5)
            XCTAssertEqual(session.transports.count, index + 1)
            scheduler.advance(by: 0.5)
            elapsed += delay

            XCTAssertEqual(manager.state, .connecting)
            XCTAssertEqual(session.transports.count, index + 2)
            XCTAssertTrue(scheduler.jobs[backoffIndex].cancelled)
            scheduler.fireCapturedJob(at: backoffIndex)
            let socket = try XCTUnwrap(session.transports.last)
            XCTAssertEqual(socket.connectCount, 1)
            socket.emit(.terminated(.error))
        }

        XCTAssertEqual(manager.state, .failed)
        XCTAssertTrue(scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })
        for index in scheduler.jobs.indices {
            scheduler.fireCapturedJob(at: index)
        }
        scheduler.advance(by: 60)
        XCTAssertEqual(session.transports.map(\.connectCount), Array(repeating: 1, count: 6))
        XCTAssertEqual(session.transports.map(\.disconnectCount), Array(repeating: 1, count: 6))
        XCTAssertEqual(manager.state, .failed)
    }

    @MainActor
    func testConnectionStateTransitions() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        var states = [manager.state]
        manager.onStateChange = { states.append($0) }

        manager.start()
        let staleCallback = try XCTUnwrap(session.transport.onEvent)
        staleCallback(.connected)
        staleCallback(.terminated(.closed(code: 1000)))
        scheduler.advance(by: 1)
        staleCallback(.connected)
        scheduler.fireCapturedJob(at: 0)

        XCTAssertEqual(manager.state, .connecting)
        let retryTransport = try XCTUnwrap(session.transports.last)
        XCTAssertFalse(retryTransport === session.transport)
        retryTransport.emit(.connected)
        XCTAssertEqual(states, [.idle, .connecting, .connected, .reconnecting(attempt: 1), .connecting, .connected])
        manager.stop()
    }

    @MainActor
    func testHandshakeDoesNotRestoreRetryBudget() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        session.transport.emit(.terminated(.error))
        scheduler.advance(by: 1)

        let retryTransport = try XCTUnwrap(session.transports.last)
        retryTransport.emit(.connected)
        retryTransport.emit(.terminated(.closed(code: 1000)))

        XCTAssertEqual(manager.state, .reconnecting(attempt: 2))
        scheduler.fireCapturedJob(at: 1)
        XCTAssertEqual(manager.state, .reconnecting(attempt: 2))
        XCTAssertEqual(session.transports.count, 2)
        let pending = scheduler.jobs.filter { !$0.cancelled && !$0.fired }
        XCTAssertEqual(pending.map(\.deadline), [3])
    }

    @MainActor
    func testStopDuringBackoffPreventsAnotherSocket() throws {
        let session = try makeSession()
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        session.transport.emit(.terminated(.error))

        manager.stop()
        scheduler.fireCapturedJob(at: 1)
        scheduler.advance(by: 60)

        XCTAssertEqual(manager.state, .idle)
        XCTAssertTrue(scheduler.jobs[1].cancelled)
        XCTAssertEqual(session.transports.count, 1)
        XCTAssertEqual(session.transport.disconnectCount, 1)
    }

    @MainActor
    private func makeSession() throws -> Session {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let factory = TransportFactory()
        let scheduler = FakeScheduler()
        let manager = ConnectionManager(
            url: url, makeTransport: factory.make, scheduler: scheduler, store: MessageStore()
        )
        return Session(manager: manager, factory: factory, scheduler: scheduler)
    }
}

@MainActor
private final class TransportFactory {
    let first = MockTransport()
    private(set) var transports: [MockTransport] = []

    func make(_: URL) -> any WebSocketTransport {
        let transport = transports.isEmpty ? first : MockTransport()
        transports.append(transport)
        return transport
    }
}

@MainActor
private struct Session {
    let manager: ConnectionManager
    let factory: TransportFactory
    let scheduler: FakeScheduler

    var transport: MockTransport {
        factory.first
    }

    var transports: [MockTransport] {
        factory.transports
    }
}
