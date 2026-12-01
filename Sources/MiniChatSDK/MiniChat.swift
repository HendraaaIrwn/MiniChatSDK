import UIKit

public enum MiniChat {
    @MainActor
    public static func makeChatViewController() -> UIViewController {
        MiniChatViewController()
    }
}

private final class MiniChatViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        title = "MiniChat"
        view.backgroundColor = .white

        let label = UILabel()
        label.text = "MiniChatSDK"
        label.textColor = .black
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
        ])
    }
}
