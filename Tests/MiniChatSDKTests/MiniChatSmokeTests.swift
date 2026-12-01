import MiniChatSDK
import XCTest

final class MiniChatSmokeTests: XCTestCase {
    @MainActor
    func testFactoryCreatesIndependentChatControllers() {
        let first = MiniChat.makeChatViewController()
        let second = MiniChat.makeChatViewController()

        first.loadViewIfNeeded()
        second.loadViewIfNeeded()

        XCTAssertFalse(first === second)
        XCTAssertEqual(first.title, "MiniChat")
        XCTAssertEqual(second.title, "MiniChat")
    }
}
