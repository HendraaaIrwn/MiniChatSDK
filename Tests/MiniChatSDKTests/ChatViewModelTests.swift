@testable import MiniChatSDK
import XCTest

final class ChatViewModelTests: XCTestCase {
    @MainActor
    func testRapidSendConsumesOneDraftAndRetypingCreatesNewID() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        let text = "  Hello 👩‍💻  "
        viewModel.updateDraft(text)
        XCTAssertTrue(viewModel.snapshot.canSend)
        var snapshots: [ChatSnapshot] = []
        viewModel.onSnapshot = { [weak viewModel] snapshot in
            snapshots.append(snapshot)
            if snapshot.messages.count == 1, snapshot.draft.isEmpty {
                viewModel?.send()
            }
        }

        viewModel.send()
        viewModel.send()

        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(viewModel.snapshot.messages.map(\.text), [text])
        XCTAssertEqual(viewModel.snapshot.draft, "")
        XCTAssertEqual(viewModel.snapshot.messages.first?.kind, .outgoing(.queued))
        XCTAssertTrue(session.sockets().isEmpty)

        viewModel.updateDraft(text)
        viewModel.send()
        let messages = viewModel.snapshot.messages
        XCTAssertEqual(messages.map(\.text), [text, text])
        XCTAssertEqual(Set(messages.map(\.id)).count, 2)
        XCTAssertTrue(viewModel.snapshot.draft.isEmpty)
        XCTAssertFalse(viewModel.snapshot.canSend)
    }

    @MainActor
    func testRejectedDraftRemainsEditableForInvalidInputAndFullQueue() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        let invalidDrafts = [" \n\t", String(repeating: "a", count: 2001), String(repeating: "👩‍💻", count: 1500)]
        for draft in invalidDrafts {
            viewModel.updateDraft(draft)
            XCTAssertFalse(viewModel.snapshot.canSend)
            viewModel.send()
            XCTAssertEqual(viewModel.snapshot.draft, draft)
            XCTAssertNotNil(viewModel.snapshot.validationMessage)
            XCTAssertTrue(viewModel.snapshot.messages.isEmpty)
        }

        for index in 0 ..< 100 {
            try session.store.enqueue("queued \(index)")
        }
        let messages = viewModel.snapshot.messages
        viewModel.updateDraft("keep this draft")
        XCTAssertFalse(viewModel.snapshot.canSend)
        viewModel.send()
        XCTAssertEqual(viewModel.snapshot.draft, "keep this draft")
        XCTAssertEqual(viewModel.snapshot.messages, messages)
        XCTAssertTrue(viewModel.snapshot.validationMessage?.contains("queue is full") == true)

        viewModel.start()
        let socket = try XCTUnwrap(session.sockets().last)
        socket.emit(.connected)
        try socket.emit(.text(XCTUnwrap(socket.sentTexts.first)))
        XCTAssertTrue(viewModel.snapshot.canSend)
        XCTAssertNil(viewModel.snapshot.validationMessage)
        XCTAssertEqual(viewModel.snapshot.draft, "keep this draft")
        viewModel.stop()
    }

    @MainActor
    func testFailedSessionAcceptsDraftAndRetryRestoresQueuedState() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        viewModel.start()
        for delay in [1.0, 2, 4, 8, 16] {
            try XCTUnwrap(session.sockets().last).emit(.terminated(.error))
            session.scheduler.advance(by: delay)
        }
        try XCTUnwrap(session.sockets().last).emit(.terminated(.error))
        XCTAssertEqual(viewModel.snapshot.connection, .failed)

        viewModel.updateDraft("keep while failed")
        XCTAssertTrue(viewModel.snapshot.canSend)
        viewModel.send()

        let failed = try XCTUnwrap(viewModel.snapshot.messages.first)
        XCTAssertEqual(failed.kind, .outgoing(.failed))
        XCTAssertEqual(viewModel.snapshot.draft, "")
        XCTAssertEqual(viewModel.snapshot.connection, .failed)
        XCTAssertEqual(session.sockets().count, 6)

        viewModel.retry()
        XCTAssertEqual(viewModel.snapshot.connection, .connecting)
        XCTAssertEqual(viewModel.snapshot.messages.first?.id, failed.id)
        XCTAssertEqual(viewModel.snapshot.messages.first?.kind, .outgoing(.queued))
        XCTAssertEqual(session.sockets().count, 7)
        viewModel.stop()
    }

    @MainActor
    func testConnectedSendClearsDraftBeforePublishingAndExposesInvalidReply() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        viewModel.start()
        let socket = try XCTUnwrap(session.sockets().last)
        socket.emit(.connected)
        var snapshots: [ChatSnapshot] = []
        viewModel.updateDraft("connected")
        viewModel.onSnapshot = { snapshots.append($0) }

        viewModel.send()

        XCTAssertEqual(socket.sentTexts.count, 1)
        XCTAssertEqual(snapshots.map(\.draft), ["", ""])
        XCTAssertEqual(snapshots.map { $0.messages.first?.kind }, [.outgoing(.queued), .outgoing(.sending)])

        socket.emit(.invalidFrame)
        XCTAssertNotNil(viewModel.snapshot.nonfatalError)
        XCTAssertEqual(viewModel.snapshot.messages.first?.kind, .outgoing(.sending))
        let noticeCount = snapshots.count
        socket.emit(.invalidFrame)
        XCTAssertEqual(snapshots.count, noticeCount)
        viewModel.stop()
    }

    @MainActor
    func testInvalidFrameNoticeExpiresOncePerConnection() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        viewModel.start()
        let first = try XCTUnwrap(session.sockets().last)
        first.emit(.connected)
        first.emit(.invalidFrame)
        XCTAssertNotNil(viewModel.snapshot.nonfatalError)

        session.scheduler.advance(by: 4)
        XCTAssertNil(viewModel.snapshot.nonfatalError)
        first.emit(.invalidFrame)
        XCTAssertNil(viewModel.snapshot.nonfatalError)

        first.emit(.terminated(.error))
        XCTAssertEqual(viewModel.snapshot.reconnectAttempt, 1)
        session.scheduler.advance(by: 1)
        let second = try XCTUnwrap(session.sockets().last)
        XCTAssertEqual(viewModel.snapshot.connection, .connecting)
        XCTAssertEqual(viewModel.snapshot.reconnectAttempt, 1)
        second.emit(.connected)
        XCTAssertNil(viewModel.snapshot.reconnectAttempt)
        second.emit(.invalidFrame)
        XCTAssertNotNil(viewModel.snapshot.nonfatalError)

        viewModel.stop()
        XCTAssertNil(viewModel.snapshot.nonfatalError)
        session.scheduler.advance(by: 4)
        XCTAssertNil(viewModel.snapshot.nonfatalError)
    }

    @MainActor
    func testCancelledNoticeExpiryDoesNotClearReplacementNotice() throws {
        let session = try makeSession()
        let viewModel = session.viewModel
        viewModel.start()
        let first = try XCTUnwrap(session.sockets().last)
        first.emit(.connected)
        first.emit(.invalidFrame)
        let cancelledExpiry = try XCTUnwrap(session.scheduler.jobs.indices.last)

        first.emit(.terminated(.error))
        XCTAssertTrue(session.scheduler.jobs[cancelledExpiry].cancelled)
        session.scheduler.advance(by: 1)
        let second = try XCTUnwrap(session.sockets().last)
        second.emit(.connected)
        second.emit(.invalidFrame)

        session.scheduler.fireCapturedJob(at: cancelledExpiry)
        XCTAssertNotNil(viewModel.snapshot.nonfatalError)
        session.scheduler.advance(by: 4)
        XCTAssertNil(viewModel.snapshot.nonfatalError)
        viewModel.stop()
    }

    @MainActor
    private func makeSession() throws -> ViewModelSession {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let store = MessageStore()
        let scheduler = FakeScheduler()
        var transports: [MockTransport] = []
        let manager = ConnectionManager(url: url, makeTransport: { _ in
            let socket = MockTransport()
            transports.append(socket)
            return socket
        }, scheduler: scheduler, store: store)
        return ViewModelSession(
            viewModel: ChatViewModel(store: store, manager: manager, noticeScheduler: scheduler),
            store: store,
            scheduler: scheduler,
            sockets: { transports }
        )
    }
}

private struct ViewModelSession {
    let viewModel: ChatViewModel
    let store: MessageStore
    let scheduler: FakeScheduler
    let sockets: () -> [MockTransport]
}
