@testable import MiniChatSDK
import UIKit
import XCTest

final class ConnectionManagerLifecycleTests: XCTestCase {
    @MainActor
    func testProvenConnectionResumesImmediatelyOnlyOnce() throws {
        let session = try LifecycleSession()
        let manager = session.manager
        let store = session.store
        let scheduler = session.scheduler
        let confirmed = try store.enqueue("confirmed")
        manager.start()
        let initial = try session.socket()
        initial.emit(.connected)
        try initial.emit(.text(frame(for: confirmed)))
        XCTAssertTrue(manager.isGenerationProvenHealthy)

        let pending = try store.enqueue("pending")
        manager.drainIfPossible()
        let oldEvent = try XCTUnwrap(initial.onEvent)
        manager.suspend()
        manager.suspend()
        manager.start()
        try oldEvent(.text(frame(for: pending)))

        XCTAssertEqual(manager.state, .idle)
        XCTAssertEqual(session.sockets().count, 1)
        XCTAssertEqual(store.pendingMessages, [pending])
        XCTAssertTrue(scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })
        XCTAssertEqual(initial.disconnectCount, 1)

        manager.resume()
        manager.resume()
        XCTAssertEqual(manager.state, .connecting)
        XCTAssertEqual(session.sockets().count, 2)

        let replacement = try session.socket()
        replacement.emit(.connected)
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        let frames = try replacement.sentTexts.map(EchoEnvelope.decodeTextFrame)
        XCTAssertEqual(frames, [EchoEnvelope(id: pending.id, text: pending.text)])
        manager.suspend()
        manager.resume()
        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(session.sockets().count, 2)
        scheduler.advance(by: 1)
        XCTAssertEqual(session.sockets().count, 3)
        manager.stop()
    }

    @MainActor
    func testUnprovenConnectionWithUnusedBudgetResumesThroughBackoff() throws {
        let session = try LifecycleSession()
        let manager = session.manager
        manager.start()
        try session.socket().emit(.connected)
        manager.suspend()
        manager.resume()

        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(session.sockets().count, 1)
        session.scheduler.advance(by: 1)
        XCTAssertEqual(session.sockets().count, 2)
        manager.stop()
    }

    @MainActor
    func testInterruptedInitialHandshakeUsesFirstBackoff() throws {
        let session = try LifecycleSession()
        let manager = session.manager
        manager.start()
        let initial = try session.socket()
        manager.suspend()
        manager.resume()

        XCTAssertEqual(manager.state, .reconnecting(attempt: 1))
        XCTAssertEqual(initial.disconnectCount, 1)
        XCTAssertEqual(session.sockets().count, 1)
        session.scheduler.advance(by: 1)
        XCTAssertEqual(session.sockets().count, 2)
        manager.stop()
    }

    @MainActor
    func testBackoffResumesSameAttemptWithOriginalDelay() throws {
        let session = try LifecycleSession()
        let manager = session.manager
        let scheduler = session.scheduler
        manager.start()
        try session.socket().emit(.terminated(.error))
        scheduler.advance(by: 1)
        try session.socket().emit(.terminated(.error))
        let originalBackoff = scheduler.jobs.count - 1
        scheduler.advance(by: 0.5)

        manager.suspend()
        manager.suspend()
        scheduler.advance(by: 10)
        manager.resume()
        manager.resume()
        scheduler.fireCapturedJob(at: originalBackoff)
        XCTAssertTrue(scheduler.jobs[originalBackoff].cancelled)
        XCTAssertEqual(manager.state, .reconnecting(attempt: 2))

        scheduler.advance(by: 1.5)
        XCTAssertEqual(session.sockets().count, 2)
        manager.suspend()
        manager.resume()
        XCTAssertEqual(manager.state, .reconnecting(attempt: 2))
        scheduler.advance(by: 1.5)
        XCTAssertEqual(session.sockets().count, 2)
        scheduler.advance(by: 0.5)
        XCTAssertEqual(session.sockets().count, 3)
        XCTAssertEqual(manager.state, .connecting)
        manager.stop()
    }

    @MainActor
    func testFifthRetryInterruptedWhileConnectingBecomesFailedOnForeground() throws {
        try assertFifthRetrySuspensionExhaustsBudget(didHandshake: false)
    }

    @MainActor
    func testFifthRetryInterruptedAfterUnprovenHandshakeBecomesFailedOnForeground() throws {
        try assertFifthRetrySuspensionExhaustsBudget(didHandshake: true)
    }

    @MainActor
    func testForegroundDoesNotStartFreshOrTerminatedSession() throws {
        let session = try LifecycleSession()
        let manager = session.manager
        manager.resume()
        manager.suspend()
        manager.resume()
        XCTAssertTrue(session.sockets().isEmpty)

        manager.start()
        let initial = try session.socket()
        manager.resume()
        XCTAssertEqual(manager.state, .connecting)
        XCTAssertEqual(initial.connectCount, 1)

        manager.suspend()
        manager.stop()
        manager.resume()
        manager.start()
        session.scheduler.advance(by: 60)

        XCTAssertEqual(manager.state, .idle)
        XCTAssertEqual(session.sockets().count, 1)
        XCTAssertEqual(initial.disconnectCount, 1)
    }

    private func frame(for message: ChatMessage) throws -> String {
        try EchoEnvelope(id: message.id, text: message.text).encodeTextFrame()
    }

    @MainActor
    private func assertFifthRetrySuspensionExhaustsBudget(didHandshake: Bool) throws {
        let session = try LifecycleSession()
        let manager = session.manager
        let store = session.store
        let scheduler = session.scheduler
        let expected = try [store.enqueue("A"), store.enqueue("B")]
        manager.start()
        for delay in [1.0, 2, 4, 8, 16] {
            try session.socket().emit(.terminated(.error))
            scheduler.advance(by: delay)
        }
        let fifthRetry = try session.socket()
        if didHandshake {
            fifthRetry.emit(.connected)
            XCTAssertEqual(store.pendingHead?.kind, .outgoing(.sending))
        }
        XCTAssertFalse(manager.isGenerationProvenHealthy)
        let staleEvent = try XCTUnwrap(fifthRetry.onEvent)

        manager.suspend()
        manager.suspend()
        XCTAssertEqual(manager.state, .idle)
        XCTAssertEqual(store.pendingMessages, expected)
        staleEvent(.connected)
        manager.resume()
        manager.resume()
        manager.suspend()
        manager.resume()
        scheduler.advance(by: 60)

        XCTAssertEqual(manager.state, .failed)
        XCTAssertEqual(session.sockets().count, 6)
        XCTAssertEqual(store.pendingMessages.map(\.id), expected.map(\.id))
        XCTAssertTrue(store.pendingMessages.allSatisfy { $0.kind == .outgoing(.failed) })
        XCTAssertTrue(scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })
    }
}

final class ChatControllerLifecycleTests: XCTestCase {
    @MainActor
    func testControllerBackgroundAndForegroundPreservePendingMessage() throws {
        let session = try LifecycleSession()
        let screen = session.makeController()
        let confirmed = try session.store.enqueue("confirmed")
        screen.loadViewIfNeeded()
        post(UIApplication.willEnterForegroundNotification)
        XCTAssertTrue(session.sockets().isEmpty)

        screen.viewDidAppear(false)
        let initial = try session.socket()
        initial.emit(.connected)
        let confirmation = try EchoEnvelope(id: confirmed.id, text: confirmed.text).encodeTextFrame()
        initial.emit(.text(confirmation))
        let pending = try session.store.enqueue("pending")
        session.manager.drainIfPossible()

        post(UIApplication.didEnterBackgroundNotification)
        post(UIApplication.didEnterBackgroundNotification)
        XCTAssertEqual(initial.disconnectCount, 1)
        XCTAssertNil(initial.onEvent)
        XCTAssertEqual(session.store.pendingMessages, [pending])
        XCTAssertTrue(session.scheduler.jobs.allSatisfy { $0.cancelled || $0.fired })

        post(UIApplication.willEnterForegroundNotification)
        post(UIApplication.willEnterForegroundNotification)
        XCTAssertEqual(session.sockets().count, 2)
        let resumed = try session.socket()
        resumed.emit(.connected)
        XCTAssertEqual(try resumed.sentTexts.map(EchoEnvelope.decodeTextFrame), [EchoEnvelope(
            id: pending.id, text: pending.text
        )])
        screen.viewModel.stop()
    }

    @MainActor
    func testOverlayKeepsSessionAndRemovingControllerStopsRetainedRetry() throws {
        let session = try LifecycleSession()
        let screen = session.makeController()
        let parent = UIViewController()
        parent.addChild(screen)
        screen.didMove(toParent: parent)
        screen.loadViewIfNeeded()
        screen.viewDidAppear(false)
        let socket = try session.socket()
        socket.emit(.connected)
        try session.store.enqueue("still queued")

        screen.viewWillDisappear(false)
        screen.viewDidDisappear(false)
        screen.viewDidAppear(false)
        XCTAssertEqual(session.sockets().count, 1)
        XCTAssertEqual(socket.disconnectCount, 0)
        XCTAssertEqual(session.store.pendingMessages.map(\.text), ["still queued"])

        socket.emit(.terminated(.error))
        let retryJob = session.scheduler.jobs.count - 1
        XCTAssertEqual(session.manager.state, .reconnecting(attempt: 1))
        screen.willMove(toParent: nil)
        screen.removeFromParent()

        post(UIApplication.didEnterBackgroundNotification)
        post(UIApplication.willEnterForegroundNotification)
        screen.viewDidAppear(false)
        session.scheduler.fireCapturedJob(at: retryJob)
        XCTAssertEqual(session.manager.state, .idle)
        XCTAssertEqual(session.sockets().count, 1)
        XCTAssertTrue(session.scheduler.jobs[retryJob].cancelled)
        XCTAssertNil(screen.viewModel.onSnapshot)
        XCTAssertTrue(session.store.pendingMessages.isEmpty)
        XCTAssertTrue(screen.viewModel.snapshot.messages.isEmpty)
        XCTAssertEqual(screen.tableView.numberOfRows(inSection: 0), 0)
        XCTAssertNil(session.manager.onStateChange)
        XCTAssertNil(session.manager.onInvalidFrame)
    }

    @MainActor
    func testControllerDeinitStopsSessionEvenWhenViewModelIsRetained() async throws {
        let session = try LifecycleSession()
        weak var released: ChatViewController?
        let (retainedViewModel, socket) = try autoreleasepool {
            let screen = session.makeController()
            released = screen
            screen.loadViewIfNeeded()
            screen.viewDidAppear(false)
            return try (screen.viewModel, session.socket())
        }
        XCTAssertNil(released)

        let stopped = expectation(description: "Deinit stop is on the main queue")
        DispatchQueue.main.async {
            XCTAssertEqual(socket.disconnectCount, 1)
            XCTAssertNil(retainedViewModel.onSnapshot)
            stopped.fulfill()
        }
        await fulfillment(of: [stopped], timeout: 2)
    }

    @MainActor
    private func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }
}

@MainActor
private struct LifecycleSession {
    private let url: URL
    let manager: ConnectionManager
    let store: MessageStore
    let scheduler: FakeScheduler
    let sockets: () -> [MockTransport]

    init() throws {
        url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        scheduler = FakeScheduler()
        store = MessageStore()
        var transports: [MockTransport] = []
        manager = ConnectionManager(url: url, makeTransport: { _ in
            let socket = MockTransport()
            transports.append(socket)
            return socket
        }, scheduler: scheduler, store: store)
        sockets = { transports }
    }

    func socket() throws -> MockTransport {
        try XCTUnwrap(sockets().last)
    }

    func makeController() -> ChatViewController {
        let viewModel = ChatViewModel(store: store, manager: manager, noticeScheduler: scheduler)
        return ChatViewController(url: url, viewModel: viewModel)
    }
}
