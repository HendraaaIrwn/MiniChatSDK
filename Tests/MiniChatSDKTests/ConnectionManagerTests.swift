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

        XCTAssertEqual(states, [.connecting, .failed])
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

        XCTAssertEqual(states, [.connecting, .connected, .failed])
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
            scheduler: scheduler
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

    private struct Session {
        let manager: ConnectionManager
        let transport: MockTransport
        let scheduler: FakeScheduler
    }

    @MainActor
    private func makeSession() throws -> Session {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let transport = MockTransport()
        let scheduler = FakeScheduler()
        let manager = ConnectionManager(url: url, makeTransport: { _ in transport }, scheduler: scheduler)
        return Session(manager: manager, transport: transport, scheduler: scheduler)
    }
}
