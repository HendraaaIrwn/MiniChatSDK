import Foundation

@MainActor
final class ConnectionManager {
    private static let reconnectDelays: [TimeInterval] = [1, 2, 4, 8, 16]

    private(set) var state: ConnectionState = .idle
    var onStateChange: ((ConnectionState) -> Void)?

    private let url: URL
    private let makeTransport: WebSocketTransportFactory
    private let scheduler: any Scheduler
    private var transport: (any WebSocketTransport)?
    private var generation = 0
    private var retriesUsed = 0
    private var connectionTimerToken: UUID?
    private var cancelConnectionTimer: CancelScheduledWork?
    private var stopped = false

    init(url: URL, makeTransport: @escaping WebSocketTransportFactory, scheduler: any Scheduler) {
        self.url = url
        self.makeTransport = makeTransport
        self.scheduler = scheduler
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
        case .terminated where state == .connecting || state == .connected:
            recoverFromFailure()
        default:
            break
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
