import UIKit

final class MessageCell: UITableViewCell {
    static let reuseIdentifier = "MessageCell"

    private let bubble = UIView()
    private let bodyLabel = UILabel()
    private let statusLabel = UILabel()
    private let stack = UIStackView()
    private var horizontalAnchor: NSLayoutConstraint?
    private var widthLimit: NSLayoutConstraint?
    private lazy var incomingAnchor = stack.leadingAnchor.constraint(
        equalTo: contentView.layoutMarginsGuide.leadingAnchor
    )
    private lazy var outgoingAnchor = stack.trailingAnchor.constraint(
        equalTo: contentView.layoutMarginsGuide.trailingAnchor
    )

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        selectionStyle = .none
        backgroundColor = .clear
        contentView.preservesSuperviewLayoutMargins = false
        contentView.insetsLayoutMarginsFromSafeArea = false
        contentView.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)

        bodyLabel.textColor = ChatStyle.textPrimary
        bodyLabel.isAccessibilityElement = false
        bodyLabel.numberOfLines = 0
        bodyLabel.lineBreakMode = .byWordWrapping

        statusLabel.textColor = ChatStyle.textSecondary
        statusLabel.isAccessibilityElement = false
        statusLabel.textAlignment = .right
        statusLabel.numberOfLines = 0

        bubble.layer.cornerRadius = 20
        bubble.addSubview(bodyLabel)
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false

        stack.axis = .vertical
        stack.spacing = 4
        stack.addArrangedSubview(bubble)
        stack.addArrangedSubview(statusLabel)
        contentView.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let margins = contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            bodyLabel.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 8),
            bodyLabel.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 12),
            bodyLabel.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -12),
            bodyLabel.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: margins.topAnchor),
            stack.bottomAnchor.constraint(equalTo: margins.bottomAnchor)
        ])

        isAccessibilityElement = true
        applyTextStyle(for: traitCollection)
        applyDirection(isOutgoing: false, status: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        bodyLabel.text = nil
        accessibilityLabel = nil
        applyDirection(isOutgoing: false, status: nil)
    }

    func configure(with message: ChatMessage) {
        bodyLabel.text = message.text
        switch message.kind {
        case let .outgoing(status):
            applyDirection(isOutgoing: true, status: status.title)
            accessibilityLabel = "Outgoing message, \(message.text)"
        case .incoming:
            applyDirection(isOutgoing: false, status: nil)
            accessibilityLabel = "Incoming message, \(message.text)"
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            applyTextStyle(for: traitCollection)
        }
        updateBorderColor()
    }

    func applyTextStyle(for traits: UITraitCollection) {
        bodyLabel.font = .preferredFont(forTextStyle: .body, compatibleWith: traits)
        statusLabel.font = .preferredFont(forTextStyle: .caption1, compatibleWith: traits)

        let fraction: CGFloat = traits.preferredContentSizeCategory.isAccessibilityCategory ? 0.95 : 0.8
        guard widthLimit?.multiplier != fraction else { return }

        widthLimit?.isActive = false
        let limit = stack.widthAnchor.constraint(
            lessThanOrEqualTo: contentView.layoutMarginsGuide.widthAnchor, multiplier: fraction
        )
        limit.isActive = true
        widthLimit = limit
    }

    private func applyDirection(isOutgoing: Bool, status: String?) {
        horizontalAnchor?.isActive = false
        let anchor = isOutgoing ? outgoingAnchor : incomingAnchor
        anchor.isActive = true
        horizontalAnchor = anchor

        bubble.backgroundColor = isOutgoing ? ChatStyle.outgoingSurface : ChatStyle.incomingSurface
        bubble.layer.borderWidth = isOutgoing ? 0 : 1
        updateBorderColor()
        statusLabel.text = status
        statusLabel.isHidden = status == nil
        accessibilityValue = status
    }

    private func updateBorderColor() {
        bubble.layer.borderColor = ChatStyle.borderColor(ChatStyle.incomingBorder, for: traitCollection)
    }
}

private extension ChatMessage.DeliveryStatus {
    var title: String {
        switch self {
        case .queued: "Queued"
        case .sending: "Sending…"
        case .sent: "Sent"
        case .failed: "Failed"
        }
    }
}
