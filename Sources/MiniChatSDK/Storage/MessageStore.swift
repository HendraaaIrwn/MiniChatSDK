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
    var onEnqueue: (() -> Void)?
    var onChange: (([ChatMessage]) -> Void)?
    private var pendingIndices: [Int] = []
    private var enqueueStatus: ChatMessage.DeliveryStatus = .queued

    var pendingHead: ChatMessage? {
        pendingIndices.first.map { history[$0] }
    }

    var pendingMessages: [ChatMessage] {
        pendingIndices.map { history[$0] }
    }

    func validationError(for text: String) -> EnqueueError? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .blankText }
        guard text.count <= Self.maximumCharacters else { return .tooManyCharacters }
        guard text.utf8.count <= Self.maximumTextBytes else { return .textTooLarge }
        guard pendingIndices.count < Self.maximumPending else { return .queueFull }
        return nil
    }

    @discardableResult
    func enqueue(_ text: String) throws -> ChatMessage {
        if let error = validationError(for: text) {
            throw error
        }

        let envelope = EchoEnvelope(id: UUID(), text: text)
        _ = try envelope.encodeTextFrame()

        let message = ChatMessage(id: envelope.id, text: text, kind: .outgoing(enqueueStatus))
        pendingIndices.append(history.count)
        history.append(message)
        onEnqueue?()
        onChange?(history)
        return message
    }

    func clearSession() {
        pendingIndices.removeAll()
        history.removeAll()
    }

    func markHeadSending(id: UUID) {
        guard let index = pendingIndices.first, history[index].id == id,
              history[index].kind == .outgoing(.queued)
        else { return }

        history[index].kind = .outgoing(.sending)
        onChange?(history)
    }

    func requeueInFlight() {
        guard let index = pendingIndices.first, history[index].kind == .outgoing(.sending) else { return }

        history[index].kind = .outgoing(.queued)
        onChange?(history)
    }

    func failPending() {
        setPendingStatus(.failed)
    }

    func restorePendingForRetry() {
        setPendingStatus(.queued)
    }

    private func setPendingStatus(_ status: ChatMessage.DeliveryStatus) {
        enqueueStatus = status
        guard !pendingIndices.isEmpty else { return }

        for index in pendingIndices {
            history[index].kind = .outgoing(status)
        }
        onChange?(history)
    }

    func acknowledge(_ echo: EchoEnvelope, beforePublishing: () -> Void) -> Bool {
        guard let index = pendingIndices.first, history[index].kind == .outgoing(.sending),
              history[index].id == echo.id, history[index].text == echo.text
        else { return false }

        history[index].kind = .outgoing(.sent)
        pendingIndices.removeFirst()
        history.append(ChatMessage(id: UUID(), text: echo.text, kind: .incoming(relatedOutgoingID: echo.id)))
        beforePublishing()
        onChange?(history)
        return true
    }

    func hasAcknowledged(_ echo: EchoEnvelope) -> Bool {
        history.contains { $0.id == echo.id && $0.text == echo.text && $0.kind == .outgoing(.sent) }
    }
}
