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
        XCTAssertEqual(cell.accessibilityLabel, "Outgoing message, Short 👩‍💻")
        XCTAssertEqual(cell.accessibilityValue, "Sent")
        XCTAssertTrue(cell.isAccessibilityElement)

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
    func testMeasuredBubbleScalesAtAccessibilityTextSize() {
        let cell = MessageCell(style: .default, reuseIdentifier: MessageCell.reuseIdentifier)
        cell.configure(with: ChatMessage(id: UUID(), text: "One line\nAnother line", kind: .outgoing(.sent)))
        cell.applyTextStyle(for: UITraitCollection(preferredContentSizeCategory: .large))
        let normalHeight = height(of: cell)

        cell.applyTextStyle(for: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))

        XCTAssertGreaterThan(height(of: cell), 2 * normalHeight)
        XCTAssertEqual(cell.accessibilityValue, "Sent")
    }

    @MainActor
    func testChatTextContrastAndAdaptiveBorders() {
        guard #available(iOS 13.0, *) else { return }

        let pairs = [
            (ChatStyle.textPrimary, ChatStyle.canvas),
            (ChatStyle.textPrimary, ChatStyle.outgoingSurface),
            (ChatStyle.textPrimary, ChatStyle.incomingSurface),
            (ChatStyle.textPrimary, ChatStyle.composerSurface),
            (ChatStyle.textSecondary, ChatStyle.canvas),
            (ChatStyle.placeholder, ChatStyle.composerSurface),
            (ChatStyle.successText, ChatStyle.canvas),
            (ChatStyle.warningText, ChatStyle.canvas),
            (ChatStyle.errorText, ChatStyle.canvas)
        ]
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        for traits in [light, dark] {
            for (foreground, background) in pairs {
                let text = luminance(of: foreground.resolvedColor(with: traits))
                let surface = luminance(of: background.resolvedColor(with: traits))
                XCTAssertGreaterThanOrEqual((max(text, surface) + 0.05) / (min(text, surface) + 0.05), 4.5)
            }
        }
        for border in [ChatStyle.incomingBorder, ChatStyle.composerBorder] {
            XCTAssertNotEqual(ChatStyle.borderColor(border, for: light), ChatStyle.borderColor(border, for: dark))
        }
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

    @MainActor
    private func luminance(of color: UIColor) -> CGFloat {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: nil))
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
