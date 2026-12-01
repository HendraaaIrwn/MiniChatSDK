import Foundation

enum WebSocketTransportEvent: Equatable {
    enum Termination: Equatable {
        case error
        case closed(code: UInt16?)
    }

    case connected
    case text(String)
    case invalidFrame
    case terminated(Termination)
}

enum WebSocketWriteResult: Equatable {
    case completed
    case failed
}

typealias WebSocketWriteCompletion = @MainActor @Sendable (WebSocketWriteResult) -> Void

typealias WebSocketTransportFactory = @MainActor (URL) -> any WebSocketTransport

/// A transport is used for one connection attempt. Explicit disconnect stops event delivery.
@MainActor
protocol WebSocketTransport: AnyObject, Sendable {
    var onEvent: ((WebSocketTransportEvent) -> Void)? { get set }

    func connect()
    func send(text: String, completion: @escaping WebSocketWriteCompletion)
    func disconnect()
}
