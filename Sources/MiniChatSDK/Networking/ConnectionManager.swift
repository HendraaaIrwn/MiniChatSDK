import Foundation

@MainActor
final class ConnectionManager {
    private static let reconnectDelays: [TimeInterval] = [1, 2, 4, 8, 16]

    private(set) var state: ConnectionState = .idle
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
    private var stopped = false
    private var isDraining = false

    init(url: URL, makeTransport: @escaping WebSocketTransportFactory, scheduler: any Scheduler, store: MessageStore) {
        self.url = url
        self.makeTransport = makeTransport
        self.scheduler = scheduler
        self.store = store
    }

    deinit {
        let cancel = cancelConnectionTimer
        let socket = transport
        guard cancel != nil || socket != nil else { return }

        DispatchQueue.main.async {
            cancel?()
            socket?.onEvent = nil
            socket?.disconnect()
        }
    }

    func start() {
        guard state == .idle, !stopped else { return }
        beginAttempt()
    }

    func stop() {
        guard !stopped else { return }

        stopped = true
        guard state != .idle else { return }
        endAttempt(in: .idle)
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

            let attempt = generation
            store.markHeadSending(id: head.id)
            guard generation == attempt, store.pendingHead?.id == head.id else { return }
            socket.send(text: frame)
        }
    }

    private func beginAttempt() {
        state = .connecting
        generation += 1
        let attempt = generation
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
            if store.acknowledge(echo) {
                drainIfPossible()
            } else if !store.hasAcknowledged(echo) {
                onInvalidFrame?()
            }
        } catch {
            onInvalidFrame?()
        }
    }

    private func connectTimedOut(attempt: Int, token: UUID) {
        guard generation == attempt, state == .connecting, connectionTimerToken == token else { return }
        recoverFromFailure()
    }

    private func recoverFromFailure() {
        if retriesUsed < Self.reconnectDelays.count {
            endAttempt(in: .reconnecting(attempt: retriesUsed + 1))
        } else {
            endAttempt(in: .failed)
        }
    }

    private func endAttempt(in nextState: ConnectionState) {
        generation += 1
        state = nextState
        let socket = transport
        transport = nil
        invalidateConnectionTimer()
        socket?.onEvent = nil
        socket?.disconnect()
        store.requeueInFlight()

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

    private func invalidateConnectionTimer() {
        connectionTimerToken = nil
        let cancel = cancelConnectionTimer
        cancelConnectionTimer = nil
        cancel?()
    }
}
