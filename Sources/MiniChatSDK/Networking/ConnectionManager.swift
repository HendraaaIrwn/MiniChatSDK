import Foundation

@MainActor
final class ConnectionManager {
    private enum Suspension {
        case healthyConnection
        case interruptedRecovery
    }

    private struct AcknowledgementDeadline {
        let messageID: UUID
        let token: UUID
        let cancel: CancelScheduledWork
    }

    private static let idleStabilityInterval: TimeInterval = 10
    private static let reconnectDelays: [TimeInterval] = [1, 2, 4, 8, 16]
    static var maximumReconnectAttempts: Int {
        reconnectDelays.count
    }

    private(set) var state: ConnectionState = .idle
    private(set) var isGenerationProvenHealthy = false
    var onInvalidFrame: (() -> Void)?
    var onStateChange: ((ConnectionState) -> Void)?

    private let url: URL
    private let makeTransport: WebSocketTransportFactory
    private let store: MessageStore
    private let scheduler: any Scheduler
    private var transport: (any WebSocketTransport)?
    private var generation = 0
    private var retriesUsed = 0
    private var connectionTimerToken: UUID?
    private var cancelConnectionTimer: CancelScheduledWork?
    private var acknowledgementDeadline: AcknowledgementDeadline?
    private var suspension: Suspension?
    private var stopped = false
    private var isDraining = false

    init(url: URL, makeTransport: @escaping WebSocketTransportFactory, scheduler: any Scheduler, store: MessageStore) {
        self.url = url
        self.makeTransport = makeTransport
        self.scheduler = scheduler
        self.store = store
        store.onEnqueue = { [weak self] in
            guard let self, state == .connected else { return }
            invalidateConnectionTimer()
        }
    }

    deinit {
        let cancel = cancelConnectionTimer
        let cancelAcknowledgement = acknowledgementDeadline?.cancel
        let socket = transport
        guard cancel != nil || cancelAcknowledgement != nil || socket != nil else { return }

        DispatchQueue.main.async {
            cancel?()
            cancelAcknowledgement?()
            socket?.onEvent = nil
            socket?.disconnect()
        }
    }

    func start() {
        guard state == .idle, suspension == nil, !stopped else { return }
        beginAttempt()
    }

    func retry() {
        guard state == .failed, !stopped else { return }

        retriesUsed = 0
        beginAttempt(restoringFailedQueue: true)
    }

    func drainIfPossible() {
        guard !isDraining else { return }

        isDraining = true
        defer { isDraining = false }
        while state == .connected {
            guard let socket = transport, let head = store.pendingHead, head.kind == .outgoing(.queued) else { return }

            let frame: String
            do {
                frame = try EchoEnvelope(id: head.id, text: head.text).encodeTextFrame()
            } catch {
                recoverFromFailure()
                return
            }

            invalidateConnectionTimer()
            let attempt = generation
            let messageID = head.id
            let token = scheduleAcknowledgementDeadline(messageID: messageID, attempt: attempt)
            store.markHeadSending(id: messageID)
            guard isAwaitingAcknowledgement(messageID: messageID, attempt: attempt, token: token) else { return }
            socket.send(text: frame) { [weak self] result in
                guard result == .failed else { return }
                self?.failUnacknowledgedSend(messageID: messageID, attempt: attempt, token: token)
            }
        }
    }

    private func beginAttempt(restoringFailedQueue: Bool = false) {
        state = .connecting
        generation += 1
        isGenerationProvenHealthy = false
        let attempt = generation
        if restoringFailedQueue {
            store.restorePendingForRetry()
            guard generation == attempt else { return }
        }
        let socket = makeTransport(url)
        transport = socket
        socket.onEvent = { [weak self] event in
            self?.receive(event, attempt: attempt)
        }

        let token = UUID()
        connectionTimerToken = token
        cancelConnectionTimer = scheduler.schedule(after: 10) { [weak self] in
            self?.connectTimedOut(attempt: attempt, token: token)
        }
        onStateChange?(.connecting)

        guard generation == attempt, state == .connecting else { return }
        socket.connect()
    }

    private func receive(_ event: WebSocketTransportEvent, attempt: Int) {
        guard generation == attempt else { return }

        switch event {
        case .connected where state == .connecting:
            state = .connected
            invalidateConnectionTimer()
            scheduleIdleStabilityIfPossible()
            onStateChange?(.connected)
            drainIfPossible()
        case let .text(frame) where state == .connected:
            receiveEcho(frame)
        case .invalidFrame where state == .connected:
            onInvalidFrame?()
        case .terminated where state == .connecting || state == .connected:
            recoverFromFailure()
        default:
            break
        }
    }

    private func receiveEcho(_ frame: String) {
        do {
            let echo = try EchoEnvelope.decodeTextFrame(frame)
            let acknowledged = store.acknowledge(echo) {
                invalidateAcknowledgementDeadline()
                recordHealthProof()
                scheduleIdleStabilityIfPossible()
            }
            if acknowledged {
                drainIfPossible()
            } else if !store.hasAcknowledged(echo) {
                onInvalidFrame?()
            }
        } catch {
            onInvalidFrame?()
        }
    }

    private func scheduleAcknowledgementDeadline(messageID: UUID, attempt: Int) -> UUID {
        invalidateAcknowledgementDeadline()
        let token = UUID()
        let cancel = scheduler.schedule(after: 10) { [weak self] in
            self?.failUnacknowledgedSend(messageID: messageID, attempt: attempt, token: token)
        }
        acknowledgementDeadline = AcknowledgementDeadline(messageID: messageID, token: token, cancel: cancel)
        return token
    }

    private func isAwaitingAcknowledgement(messageID: UUID, attempt: Int, token: UUID) -> Bool {
        guard state == .connected, generation == attempt, acknowledgementDeadline?.token == token,
              acknowledgementDeadline?.messageID == messageID, let head = store.pendingHead
        else { return false }

        return head.id == messageID && head.kind == .outgoing(.sending)
    }

    private func failUnacknowledgedSend(messageID: UUID, attempt: Int, token: UUID) {
        guard isAwaitingAcknowledgement(messageID: messageID, attempt: attempt, token: token) else { return }
        recoverFromFailure()
    }

    private func scheduleIdleStabilityIfPossible() {
        guard state == .connected, connectionTimerToken == nil,
              store.pendingHead == nil, acknowledgementDeadline == nil
        else { return }

        let attempt = generation
        let token = UUID()
        connectionTimerToken = token
        cancelConnectionTimer = scheduler.schedule(after: Self.idleStabilityInterval) { [weak self] in
            self?.idleStabilityElapsed(attempt: attempt, token: token)
        }
    }

    private func idleStabilityElapsed(attempt: Int, token: UUID) {
        guard state == .connected, generation == attempt, connectionTimerToken == token,
              store.pendingHead == nil, acknowledgementDeadline == nil
        else { return }

        invalidateConnectionTimer()
        recordHealthProof()
    }

    private func recordHealthProof() {
        retriesUsed = 0
        isGenerationProvenHealthy = true
    }

    private func connectTimedOut(attempt: Int, token: UUID) {
        guard generation == attempt, state == .connecting, connectionTimerToken == token else { return }
        recoverFromFailure()
    }

    private func recoverFromFailure() {
        if retriesUsed < Self.maximumReconnectAttempts {
            endAttempt(in: .reconnecting(attempt: retriesUsed + 1))
        } else {
            endAttempt(in: .failed)
        }
    }

    private func endAttempt(in nextState: ConnectionState) {
        generation += 1
        isGenerationProvenHealthy = false
        state = nextState
        let socket = transport
        transport = nil
        invalidateConnectionTimer()
        invalidateAcknowledgementDeadline()
        socket?.onEvent = nil
        socket?.disconnect()

        guard state == nextState else { return }
        if nextState == .failed {
            store.failPending()
        } else {
            store.requeueInFlight()
        }

        guard state == nextState else { return }
        if case let .reconnecting(attempt) = nextState {
            scheduleReconnect(attempt: attempt)
        }
        onStateChange?(nextState)
    }

    private func scheduleReconnect(attempt: Int) {
        let epoch = generation
        let token = UUID()
        connectionTimerToken = token
        cancelConnectionTimer = scheduler.schedule(after: Self.reconnectDelays[attempt - 1]) { [weak self] in
            self?.reconnect(attempt: attempt, epoch: epoch, token: token)
        }
    }

    private func reconnect(attempt: Int, epoch: Int, token: UUID) {
        guard generation == epoch, connectionTimerToken == token,
              state == .reconnecting(attempt: attempt), attempt == retriesUsed + 1
        else { return }

        invalidateConnectionTimer()
        retriesUsed += 1
        beginAttempt()
    }

    private func invalidateAcknowledgementDeadline() {
        let cancel = acknowledgementDeadline?.cancel
        acknowledgementDeadline = nil
        cancel?()
    }

    private func invalidateConnectionTimer() {
        connectionTimerToken = nil
        let cancel = cancelConnectionTimer
        cancelConnectionTimer = nil
        cancel?()
    }
}

extension ConnectionManager {
    var reconnectAttempt: Int? {
        switch state {
        case let .reconnecting(attempt): attempt
        case .connecting where retriesUsed > 0: retriesUsed
        default: nil
        }
    }

    func stop() {
        guard !stopped else { return }

        stopped = true
        suspension = nil
        guard state != .idle else { return }
        endAttempt(in: .idle)
    }

    func suspend() {
        guard !stopped, suspension == nil else { return }

        switch state {
        case .connected where isGenerationProvenHealthy:
            suspension = .healthyConnection
        case .connecting, .connected, .reconnecting:
            suspension = .interruptedRecovery
        case .idle, .failed:
            return
        }

        endAttempt(in: .idle)
    }

    func resume() {
        guard state == .idle, !stopped, let suspension else { return }

        self.suspension = nil
        switch suspension {
        case .healthyConnection:
            beginAttempt()
        case .interruptedRecovery:
            recoverFromFailure()
        }
    }
}
