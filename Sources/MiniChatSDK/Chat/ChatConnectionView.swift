import UIKit

final class ChatConnectionView: UIStackView {
    private let stateRow = UIStackView()
    private let stateLabel = UILabel()
    private let noticeLabel = UILabel()
    private let validationLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let spinner: UIActivityIndicatorView = {
        if #available(iOS 13.0, *) {
            return UIActivityIndicatorView(style: .medium)
        }
        return UIActivityIndicatorView(style: .gray)
    }()

    private(set) var state = ConnectionState.idle
    private(set) var notice: String?
    var onRetry: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        axis = .vertical
        spacing = 4
        isLayoutMarginsRelativeArrangement = true
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)

        stateRow.alignment = .center
        stateRow.spacing = 8
        stateRow.isHidden = true
        let rowHeight = stateRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 28)
        rowHeight.priority = .defaultHigh
        rowHeight.isActive = true

        for label in [stateLabel, noticeLabel, validationLabel] {
            label.font = .preferredFont(forTextStyle: .footnote)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        noticeLabel.textColor = ChatStyle.errorText
        noticeLabel.isHidden = true
        validationLabel.textColor = ChatStyle.errorText
        validationLabel.isHidden = true

        spinner.color = ChatStyle.textSecondary
        spinner.hidesWhenStopped = true
        spinner.isAccessibilityElement = false
        spinner.stopAnimating()

        retryButton.setTitle("Retry", for: .normal)
        retryButton.accessibilityHint = "Reconnects and resumes delivery of pending messages."
        retryButton.tintColor = ChatStyle.textPrimary
        retryButton.titleLabel?.font = .preferredFont(forTextStyle: .footnote)
        retryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        retryButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        let retryWidth = retryButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)
        retryWidth.priority = .defaultHigh
        retryWidth.isActive = true
        retryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        retryButton.addTarget(self, action: #selector(retry), for: .touchUpInside)
        retryButton.isHidden = true
        retryButton.isEnabled = false

        for view in [spinner, stateLabel, retryButton] {
            stateRow.addArrangedSubview(view)
        }
        addArrangedSubview(stateRow)
        addArrangedSubview(noticeLabel)
        addArrangedSubview(validationLabel)
    }

    @available(*, unavailable)
    required init(coder _: NSCoder) {
        fatalError("Use init(frame:) to create a chat connection view.")
    }

    func render(_ snapshot: ChatSnapshot) {
        if state != snapshot.connection {
            state = snapshot.connection
            renderState(reconnectAttempt: snapshot.reconnectAttempt)
        }
        if notice != snapshot.nonfatalError {
            notice = snapshot.nonfatalError
            noticeLabel.text = notice
            noticeLabel.isHidden = notice == nil
        }
    }

    func renderDraftValidation(_ message: String?) {
        guard validationLabel.text != message else { return }

        validationLabel.text = message
        validationLabel.isHidden = message == nil
    }

    private func renderState(reconnectAttempt: Int?) {
        stateRow.isHidden = state == .idle
        retryButton.isHidden = state != .failed
        retryButton.isEnabled = state == .failed

        if state == .connecting {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }

        if let reconnectAttempt {
            stateLabel.text = "Reconnecting (\(reconnectAttempt)/\(ConnectionManager.maximumReconnectAttempts))…"
            stateLabel.textColor = ChatStyle.warningText
            return
        }

        switch state {
        case .idle:
            stateLabel.text = nil
        case .connecting, .reconnecting:
            stateLabel.text = "Connecting…"
            stateLabel.textColor = ChatStyle.textSecondary
        case .connected:
            stateLabel.text = "Connected"
            stateLabel.textColor = ChatStyle.successText
        case .failed:
            stateLabel.text = "Connection lost."
            stateLabel.textColor = ChatStyle.errorText
        }
    }

    @objc private func retry() {
        guard state == .failed, retryButton.isEnabled else { return }
        onRetry?()
    }
}

final class ChatEmptyStateView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)

        let title = UILabel()
        title.text = "No messages yet"
        title.accessibilityTraits.insert(.header)
        title.font = .preferredFont(forTextStyle: .headline)
        title.textColor = ChatStyle.textPrimary

        let detail = UILabel()
        detail.text = "Send a message to start."
        detail.font = .preferredFont(forTextStyle: .subheadline)
        detail.textColor = ChatStyle.textSecondary

        for label in [title, detail] {
            label.textAlignment = .center
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }

        let stack = UIStackView(arrangedSubviews: [title, detail])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }
}
