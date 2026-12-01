@testable import MiniChatSDK
import UIKit
import XCTest

final class MiniChatTests: XCTestCase {
    @MainActor
    func testConfigurationValidationAndSessionSnapshots() throws {
        XCTAssertThrowsError(try MiniChat.makeChatViewController()) { error in
            XCTAssertEqual(error as? MiniChatConfigurationError, .notConfigured)
        }

        let localURL = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let remoteURL = try XCTUnwrap(URL(string: "wss://example.org:443/socket?room=demo"))
        let invalidURLs = try [
            URL(string: "https://example.org"),
            URL(string: "ws:///socket"),
            URL(string: "ws://[abc]:8080"),
            URL(string: "ws://[::bad::1]:8080"),
            URL(string: "ws://example.org/#"),
            URL(string: "ws://example.org/#topic"),
            URL(string: "ws://user:pass@example.org"),
            URL(string: "ws://@example.org"),
            URL(string: "ws://example.org:"),
            URL(string: "ws://example.org:0"),
            URL(string: "ws://example.org:65536"),
            URL(string: "ws://example.org:999999999999999999999"),
            URL(string: "socket", relativeTo: localURL)
        ].map { try XCTUnwrap($0) }

        XCTAssertThrowsError(try MiniChat.configure(url: invalidURLs[0]))
        XCTAssertThrowsError(try MiniChat.makeChatViewController())

        try MiniChat.configure(url: localURL)
        let first = try XCTUnwrap(try MiniChat.makeChatViewController() as? ChatViewController)
        for invalidURL in invalidURLs {
            XCTAssertThrowsError(try MiniChat.configure(url: invalidURL), invalidURL.relativeString) { error in
                XCTAssertEqual(error as? MiniChatConfigurationError, .invalidURL)
            }
        }
        let afterRejection = try XCTUnwrap(try MiniChat.makeChatViewController() as? ChatViewController)
        XCTAssertEqual(afterRejection.url, localURL)

        try MiniChat.configure(url: remoteURL)
        let next = try XCTUnwrap(try MiniChat.makeChatViewController() as? ChatViewController)
        let navigation = UINavigationController(rootViewController: UIViewController())
        navigation.pushViewController(next, animated: false)
        next.loadViewIfNeeded()

        XCTAssertTrue(navigation.topViewController === next)
        XCTAssertFalse(first === next)
        XCTAssertEqual(first.url, localURL)
        XCTAssertEqual(next.url, remoteURL)
        XCTAssertEqual(next.title, "MiniChat")
        #if canImport(Starscream)
            try assertIsolatedSessions(first, next)
        #endif

        let ipv6URL = try XCTUnwrap(URL(string: "WSS://[::1]:8080/socket"))
        try MiniChat.configure(url: ipv6URL)
        let ipv6 = try XCTUnwrap(try MiniChat.makeChatViewController() as? ChatViewController)
        XCTAssertEqual(ipv6.url.absoluteString, "wss://[::1]:8080/socket")

        let scopedIPv6 = try XCTUnwrap(URL(string: "ws://[fe80::1%25en0]:8080"))
        try MiniChat.configure(url: scopedIPv6)
        let scoped = try XCTUnwrap(try MiniChat.makeChatViewController() as? ChatViewController)
        XCTAssertEqual(scoped.url, scopedIPv6)
    }

    #if canImport(Starscream)
        @MainActor
        private func assertIsolatedSessions(_ first: ChatViewController, _ next: ChatViewController) throws {
            let firstViewModel = try XCTUnwrap(first.viewModel)
            let nextViewModel = try XCTUnwrap(next.viewModel)
            firstViewModel.updateDraft("first session")
            firstViewModel.send()
            XCTAssertFalse(firstViewModel === nextViewModel)
            XCTAssertEqual(firstViewModel.snapshot.messages.map(\.text), ["first session"])
            XCTAssertTrue(nextViewModel.snapshot.messages.isEmpty)
        }
    #endif
}
