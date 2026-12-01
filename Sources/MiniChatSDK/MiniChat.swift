import Darwin
import UIKit

/// Configure and create MiniChat screens on the main thread.
@MainActor
public enum MiniChat {
    private static var configuredURL: URL?

    /// Stores an absolute WebSocket endpoint for future screens.
    /// Use `wss` for remote endpoints and `ws` for the local demo.
    public static func configure(url: URL) throws {
        guard var components = URLComponents(string: url.relativeString),
              let scheme = components.scheme?.lowercased(),
              scheme == "ws" || scheme == "wss",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.fragment == nil,
              let serialized = components.string,
              let hostRange = components.rangeOfHost
        else {
            throw MiniChatConfigurationError.invalidURL
        }

        if serialized[hostRange.upperBound...].hasPrefix(":") {
            guard let port = components.port, (1 ... 65535).contains(port) else {
                throw MiniChatConfigurationError.invalidURL
            }
        }

        if host.hasPrefix("["), host.hasSuffix("]") {
            // Foundation accepts bracketed hosts without checking the IPv6 literal.
            let address = host.dropFirst().dropLast().prefix { $0 != "%" }
            var ipv6 = in6_addr()
            guard inet_pton(AF_INET6, String(address), &ipv6) == 1 else {
                throw MiniChatConfigurationError.invalidURL
            }
        }

        // Starscream 4.0.8 identifies TLS schemes with a case-sensitive comparison.
        components.scheme = scheme
        guard let normalizedURL = components.url else {
            throw MiniChatConfigurationError.invalidURL
        }

        configuredURL = normalizedURL
    }

    /// Creates an independent chat screen using the current endpoint.
    public static func makeChatViewController() throws -> UIViewController {
        guard let configuredURL else {
            throw MiniChatConfigurationError.notConfigured
        }

        #if canImport(Starscream)
            let store = MessageStore()
            let manager = ConnectionManager(
                url: configuredURL, makeTransport: StarscreamTransport.init(url:),
                scheduler: MainQueueScheduler(), store: store
            )
            let viewModel = ChatViewModel(store: store, manager: manager)
        #else
            // The regular manifest enables the transport after the deployment compatibility gate.
            let viewModel: ChatViewModel? = nil
        #endif
        return ChatViewController(url: configuredURL, viewModel: viewModel)
    }
}

enum MiniChatConfigurationError: LocalizedError {
    case invalidURL
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Enter a valid WebSocket URL starting with ws:// or wss://."
        case .notConfigured:
            "Configure a WebSocket endpoint before opening MiniChat."
        }
    }
}
