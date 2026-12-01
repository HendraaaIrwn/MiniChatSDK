@testable import MiniChatSDK
import UIKit
import XCTest

final class ChatPresentationTests: XCTestCase {
    @MainActor
    func testCellWrapsLongWordsAndClearsOutgoingStatusOnReuse() {
        let cell = MessageCell(style: .default, reuseIdentifier: MessageCell.reuseIdentifier)
        let outgoing = ChatMessage(id: UUID(), text: "Short 👩‍💻", kind: .outgoing(.sent))
        cell.configure(with: outgoing)
        let shortHeight = height(of: cell)
        XCTAssertEqual(cell.accessibilityValue, "Sent")

        cell.prepareForReuse()
        XCTAssertNil(cell.accessibilityValue)
        let text = "Multiline\n" + String(repeating: "longword", count: 20)
        let incoming = ChatMessage(id: UUID(), text: text, kind: .incoming(relatedOutgoingID: outgoing.id))
        cell.configure(with: incoming)
        XCTAssertGreaterThan(height(of: cell), shortHeight)
        XCTAssertEqual(cell.accessibilityLabel, "Incoming message, \(text)")
        XCTAssertNil(cell.accessibilityValue)
    }

    @MainActor
    func testChatControllerStartsInjectedSessionOnce() throws {
        let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:8080"))
        let transport = MockTransport()
        let store = MessageStore()
        let manager = ConnectionManager(
            url: url, makeTransport: { _ in transport }, scheduler: FakeScheduler(), store: store
        )
        let viewModel = ChatViewModel(store: store, manager: manager)
        let screen = ChatViewController(url: url, viewModel: viewModel)
        screen.loadViewIfNeeded()
        screen.viewDidAppear(false)
        screen.viewDidAppear(false)

        XCTAssertEqual(transport.connectCount, 1)
        viewModel.stop()
    }

    @MainActor
    private func height(of cell: MessageCell) -> CGFloat {
        cell.contentView.systemLayoutSizeFitting(
            CGSize(width: 375, height: 0),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
    }
}
