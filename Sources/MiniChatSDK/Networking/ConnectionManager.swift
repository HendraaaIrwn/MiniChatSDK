import Foundation

enum ConnectionState: Equatable {
    case idle
    case connecting
    case connected
    case failed
}

@MainActor
final class ConnectionManager {
    private(set) var state: ConnectionState = .idle
    var onStateChange: ((ConnectionState) -> Void)?

    private let url: URL
    private let makeTransport: WebSocketTransportFactory
    private let scheduler: any Scheduler
    private var transport: (any WebSocketTransport)?
    private var generation = 0
    private var connectDeadlineToken: UUID?
    private var cancelConnectDeadline: CancelScheduledWork?
    private var stopped = false

    init(url: URL, makeTransport: @escaping WebSocketTransportFactory, scheduler: any Scheduler) {
        self.url = url
        self.makeTransport = makeTransport
        self.scheduler = scheduler
    }

    deinit {
        let cancel = cancelConnectDeadline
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

        state = .connecting
        generation += 1
        let attempt = generation
        let socket = makeTransport(url)
        transport = socket
        socket.onEvent = { [weak self] event in
            self?.receive(event, attempt: attempt)
        }

        let token = UUID()
        connectDeadlineToken = token
        cancelConnectDeadline = scheduler.schedule(after: 10) { [weak self] in
            self?.connectTimedOut(attempt: attempt, token: token)
        }
        onStateChange?(.connecting)

        guard generation == attempt, state == .connecting else { return }
        socket.connect()
    }

    func stop() {
        guard !stopped else { return }

        stopped = true
        guard state != .idle else { return }
        endAttempt(in: .idle)
    }

    private func receive(_ event: WebSocketTransportEvent, attempt: Int) {
        guard generation == attempt else { return }

        switch event {
        case .connected where state == .connecting:
            state = .connected
            invalidateConnectDeadline()
            onStateChange?(.connected)
        case .terminated where state == .connecting || state == .connected:
            endAttempt(in: .failed)
        default:
            break
        }
    }

    private func connectTimedOut(attempt: Int, token: UUID) {
        guard generation == attempt, state == .connecting, connectDeadlineToken == token else { return }
        endAttempt(in: .failed)
    }

    private func endAttempt(in nextState: ConnectionState) {
        generation += 1
        state = nextState
        let socket = transport
        transport = nil
        invalidateConnectDeadline()
        socket?.onEvent = nil
        socket?.disconnect()
        onStateChange?(nextState)
    }

    private func invalidateConnectDeadline() {
        connectDeadlineToken = nil
        let cancel = cancelConnectDeadline
        cancelConnectDeadline = nil
        cancel?()
    }
}
