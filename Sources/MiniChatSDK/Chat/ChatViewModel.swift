import Foundation

@MainActor
final class ChatViewModel {
    private let store: MessageStore
    private let manager: ConnectionManager
    private let noticeScheduler: any Scheduler
    private var draft = ""
    private var enqueueError: String?
    private var nonfatalError: String?
    private var didShowInvalidFrameNotice = false
    private var noticeExpiry: (token: UUID, cancel: CancelScheduledWork)?
    private var isEnqueuing = false

    var onSnapshot: ((ChatSnapshot) -> Void)?

    var snapshot: ChatSnapshot {
        let validationError = store.validationError(for: draft)
        return ChatSnapshot(
            messages: store.history,
            connection: manager.state,
            reconnectAttempt: manager.reconnectAttempt,
            draft: draft,
            canSend: validationError == nil,
            validationMessage: enqueueError ?? validationMessage(for: validationError),
            nonfatalError: nonfatalError
        )
    }

    init(store: MessageStore, manager: ConnectionManager, noticeScheduler: (any Scheduler)? = nil) {
        self.store = store
        self.manager = manager
        self.noticeScheduler = noticeScheduler ?? MainQueueScheduler()
        store.onChange = { [weak self] _ in self?.publishSnapshot() }
        manager.onStateChange = { [weak self] _ in
            guard let self else { return }
            let cancelExpiry = noticeExpiry?.cancel
            noticeExpiry = nil
            cancelExpiry?()
            didShowInvalidFrameNotice = false
            nonfatalError = nil
            publishSnapshot()
        }
        manager.onInvalidFrame = { [weak self] in self?.showInvalidFrameNotice() }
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
        store.onChange = nil
        manager.onStateChange = nil
        manager.onInvalidFrame = nil
        onSnapshot = nil
        store.clearSession()
        draft = ""
        enqueueError = nil
    }

    func suspend() {
        manager.suspend()
    }

    func resume() {
        manager.resume()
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

    private func showInvalidFrameNotice() {
        guard !didShowInvalidFrameNotice else { return }

        didShowInvalidFrameNotice = true
        nonfatalError = "An invalid reply was ignored."
        let token = UUID()
        let cancel = noticeScheduler.schedule(after: 4) { [weak self] in
            guard let self, noticeExpiry?.token == token else { return }
            noticeExpiry = nil
            nonfatalError = nil
            publishSnapshot()
        }
        noticeExpiry = (token, cancel)
        publishSnapshot()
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
