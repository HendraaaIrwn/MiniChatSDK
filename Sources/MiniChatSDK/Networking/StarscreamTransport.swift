// Enabled by the compatibility spike until the iOS 12 dependency gate passes.
#if canImport(Starscream)
    import Foundation
    import Starscream

    @MainActor
    final class StarscreamTransport: WebSocketTransport {
        private enum State {
            case idle
            case connecting
            case connected
            case closed
        }

        var onEvent: ((WebSocketTransportEvent) -> Void)?

        private let socket: WebSocket
        private var state = State.idle

        init(url: URL) {
            let request = URLRequest(url: url, timeoutInterval: 10)
            socket = WebSocket(request: request, useCustomEngine: true)
            socket.callbackQueue = .main
        }

        func connect() {
            guard state == .idle else { return }

            state = .connecting
            socket.onEvent = { [weak self] event in
                self?.receive(event)
            }
            socket.connect()
        }

        func send(text: String, completion: @escaping WebSocketWriteCompletion) {
            guard state == .connected else {
                completion(.failed)
                return
            }

            // Starscream's write callback provides no per-write error.
            socket.write(string: text) {
                DispatchQueue.main.async {
                    completion(.completed)
                }
            }
        }

        func disconnect() {
            let wasConnected = state == .connected
            guard state != .closed else { return }

            state = .closed
            onEvent = nil
            socket.onEvent = nil
            if wasConnected {
                socket.disconnect()
            } else {
                socket.forceDisconnect()
            }
        }

        private func receive(_ event: WebSocketEvent) {
            switch event {
            case .connected where state == .connecting:
                state = .connected
                onEvent?(.connected)
            case let .text(text) where state == .connected:
                onEvent?(.text(text))
            case .binary where state == .connected:
                onEvent?(.invalidFrame)
            case .error:
                terminate(.error)
            case let .disconnected(_, code):
                terminate(.closed(code: code))
            case .cancelled, .peerClosed:
                terminate(.closed(code: nil))
            default:
                break
            }
        }

        private func terminate(_ reason: WebSocketTransportEvent.Termination) {
            let handler = onEvent
            state = .closed
            onEvent = nil
            socket.onEvent = nil
            socket.forceDisconnect()
            handler?(.terminated(reason))
        }
    }
#endif
