import MiniChatSDK
import UIKit

final class EndpointViewController: UIViewController {
    private let endpointField = UITextField()

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "MiniChat Example"
        view.backgroundColor = .white

        let label = UILabel()
        label.text = "WebSocket URL"
        label.textColor = .black
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true

        endpointField.text = "ws://127.0.0.1:8080"
        endpointField.accessibilityLabel = label.text
        endpointField.borderStyle = .roundedRect
        endpointField.keyboardType = .URL
        endpointField.autocapitalizationType = .none
        endpointField.autocorrectionType = .no
        endpointField.clearButtonMode = .whileEditing
        endpointField.font = .preferredFont(forTextStyle: .body)
        endpointField.adjustsFontForContentSizeCategory = true

        let openButton = UIButton(type: .system)
        openButton.setTitle("Open Chat", for: .normal)
        openButton.addTarget(self, action: #selector(openChat), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [label, endpointField, openButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let guides = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: guides.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: guides.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: guides.trailingAnchor, constant: -20),
            endpointField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            openButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    @objc private func openChat() {
        let input = endpointField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let url = URL(string: input) else {
            showEndpointError("Enter a valid WebSocket URL starting with ws:// or wss://.")
            return
        }

        do {
            try MiniChat.configure(url: url)
            let chat = try MiniChat.makeChatViewController()
            view.endEditing(true)
            navigationController?.pushViewController(chat, animated: true)
        } catch {
            showEndpointError(error.localizedDescription)
        }
    }

    private func showEndpointError(_ message: String) {
        let alert = UIAlertController(title: "Unable to open chat", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
