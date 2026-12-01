import Foundation

@MainActor
final class MessageStore {
    enum EnqueueError: Error, Equatable {
        case blankText
        case tooManyCharacters
        case textTooLarge
        case queueFull
    }

    private static let maximumCharacters = 2000
    private static let maximumTextBytes = 16 * 1024
    private static let maximumPending = 100

    private(set) var history: [ChatMessage] = []
    private var pendingIndices: [Int] = []

    var pendingMessages: [ChatMessage] {
        pendingIndices.map { history[$0] }
    }

    @discardableResult
    func enqueue(_ text: String, initiallyFailed: Bool = false) throws -> ChatMessage {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EnqueueError.blankText
        }
        guard text.count <= Self.maximumCharacters else {
            throw EnqueueError.tooManyCharacters
        }
        guard text.utf8.count <= Self.maximumTextBytes else {
            throw EnqueueError.textTooLarge
        }
        guard pendingIndices.count < Self.maximumPending else {
            throw EnqueueError.queueFull
        }

        let envelope = EchoEnvelope(id: UUID(), text: text)
        _ = try envelope.encodeTextFrame()

        let message = ChatMessage(id: envelope.id, text: text, kind: .outgoing(initiallyFailed ? .failed : .queued))
        pendingIndices.append(history.count)
        history.append(message)
        return message
    }
}
