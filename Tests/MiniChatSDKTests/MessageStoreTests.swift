@testable import MiniChatSDK
import XCTest

final class MessageStoreTests: XCTestCase {
    @MainActor
    func testEnqueuePreservesTextOrderAndDistinctIDsForIdenticalInput() throws {
        let store = MessageStore()
        let text = "  Halo 👩‍💻\n\t"
        let first = try store.enqueue(text)
        let second = try store.enqueue(text)
        let third = try store.enqueue("third")

        XCTAssertEqual(first.text, text)
        XCTAssertEqual(second.text, text)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.kind, .outgoing(.queued))
        XCTAssertEqual(store.history, [first, second, third])
        XCTAssertEqual(store.pendingMessages, [first, second, third])
    }

    @MainActor
    func testTextLimitsRejectInputWithoutChangingHistoryOrPendingOrder() throws {
        let store = MessageStore()
        let characterBoundary = String(repeating: "é", count: 2000)
        let byteBoundary = String(repeating: "👩‍💻", count: 1489) + "abcde"
        let first = try store.enqueue(characterBoundary)
        XCTAssertEqual(byteBoundary.utf8.count, 16 * 1024)
        let second = try store.enqueue(byteBoundary)

        for text in ["", "  \n\t"] {
            XCTAssertThrowsError(try store.enqueue(text)) { error in
                XCTAssertEqual(error as? MessageStore.EnqueueError, .blankText)
            }
        }
        XCTAssertThrowsError(try store.enqueue(characterBoundary + "x")) { error in
            XCTAssertEqual(error as? MessageStore.EnqueueError, .tooManyCharacters)
        }
        XCTAssertThrowsError(try store.enqueue(byteBoundary + "x")) { error in
            XCTAssertEqual(error as? MessageStore.EnqueueError, .textTooLarge)
        }
        XCTAssertEqual(store.history, [first, second])
        XCTAssertEqual(store.pendingMessages, [first, second])
    }

    @MainActor
    func testPendingCapacityIncludesFailedAndPreservesExistingMessages() throws {
        let store = MessageStore()
        store.failPending()
        let first = try store.enqueue("first")
        for index in 1 ..< 100 {
            try store.enqueue("message \(index)")
        }
        let before = store.pendingMessages
        XCTAssertEqual(first.kind, .outgoing(.failed))
        XCTAssertEqual(before.count, 100)
        XCTAssertTrue(before.allSatisfy { $0.kind == .outgoing(.failed) })
        XCTAssertThrowsError(try store.enqueue("overflow")) { error in
            XCTAssertEqual(error as? MessageStore.EnqueueError, .queueFull)
        }
        XCTAssertEqual(store.pendingMessages, before)
        XCTAssertEqual(store.history, before)
    }

    func testCodecRoundTripsExactTextAndChecksFrameLimitsBeforeDecoding() throws {
        let id = UUID()
        let sample = EchoEnvelope(id: id, text: "  quotes: \"emoji 👩‍💻\"\n")
        XCTAssertEqual(try EchoEnvelope.decodeTextFrame(sample.encodeTextFrame()), sample)

        let overhead = try EchoEnvelope(id: id, text: "").encodeTextFrame().utf8.count
        let boundary = EchoEnvelope(id: id, text: String(repeating: "a", count: 64 * 1024 - overhead))
        let frame = try boundary.encodeTextFrame()
        XCTAssertEqual(frame.utf8.count, 64 * 1024)
        XCTAssertEqual(try EchoEnvelope.decodeTextFrame(frame), boundary)

        let oversized = EchoEnvelope(id: id, text: boundary.text + "a")
        XCTAssertThrowsError(try oversized.encodeTextFrame()) { error in
            XCTAssertEqual(error as? EchoEnvelope.FrameError, .frameTooLarge)
        }
        XCTAssertThrowsError(try EchoEnvelope.decodeTextFrame(String(repeating: "?", count: 64 * 1024 + 1))) { error in
            XCTAssertEqual(error as? EchoEnvelope.FrameError, .frameTooLarge)
        }
        XCTAssertThrowsError(try EchoEnvelope.decodeTextFrame("not JSON"))
    }
}
