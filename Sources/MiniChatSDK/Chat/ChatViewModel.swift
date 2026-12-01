@MainActor
final class ChatViewModel {
    private let store: MessageStore
    private let manager: ConnectionManager
    private var draft = ""
    private var enqueueError: String?
    private var nonfatalError: String?
    private var isEnqueuing = false

    var onSnapshot: ((ChatSnapshot) -> Void)?

    var snapshot: ChatSnapshot {
        let validationError = store.validationError(for: draft)
        return ChatSnapshot(
            messages: store.history,
            connection: manager.state,
            draft: draft,
            canSend: validationError == nil,
            validationMessage: enqueueError ?? validationMessage(for: validationError),
            nonfatalError: nonfatalError
        )
    }

    init(store: MessageStore, manager: ConnectionManager) {
        self.store = store
        self.manager = manager
        store.onChange = { [weak self] _ in self?.publishSnapshot() }
        manager.onStateChange = { [weak self] _ in
            self?.nonfatalError = nil
            self?.publishSnapshot()
        }
        manager.onInvalidFrame = { [weak self] in
            guard let self, nonfatalError == nil else { return }
            nonfatalError = "An invalid reply was ignored."
            publishSnapshot()
        }
    }

    func updateDraft(_ text: String) {
        guard !draft.utf8.elementsEqual(text.utf8) else { return }

        draft = text
        enqueueError = nil
        publishSnapshot()
    }

    func start() {
        manager.start()
    }

    func stop() {
        manager.stop()
    }

    func retry() {
        manager.retry()
    }

    func send() {
        guard !draft.isEmpty, !isEnqueuing else { return }

        isEnqueuing = true
        var enqueued = false
        defer {
            isEnqueuing = false
            publishSnapshot()
            if enqueued {
                manager.drainIfPossible()
            }
        }

        do {
            try store.enqueue(draft)
            draft = ""
            enqueueError = nil
            enqueued = true
        } catch is MessageStore.EnqueueError {
            enqueueError = nil
        } catch {
            enqueueError = "The message could not be prepared. Try again."
        }
    }

    private func publishSnapshot() {
        guard !isEnqueuing else { return }
        onSnapshot?(snapshot)
    }

    private func validationMessage(for error: MessageStore.EnqueueError?) -> String? {
        switch error {
        case .blankText:
            draft.isEmpty ? nil : "Enter a message."
        case .tooManyCharacters:
            "Messages can contain up to 2,000 characters."
        case .textTooLarge:
            "This message is too large to send."
        case .queueFull:
            "The outgoing queue is full."
        case nil:
            nil
        }
    }
}
