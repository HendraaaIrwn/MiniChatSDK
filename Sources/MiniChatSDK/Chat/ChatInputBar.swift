import UIKit

final class ChatInputBar: UIView, UITextViewDelegate {
    var onDraftChange: ((String) -> Void)?
    var onSend: (() -> Void)?
    var isEditing: Bool {
        input.isFirstResponder
    }

    private let pill = UIView()
    private let input = UITextView()
    private let placeholder = UILabel()
    private let sendButton = UIButton(type: .system)
    private let sendCircle = UIView()
    private let validationLabel = UILabel()
    private var inputHeight: NSLayoutConstraint?
    private var canSendDraft = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureViews()
        installConstraints()
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func render(_ snapshot: ChatSnapshot) {
        if input.markedTextRange == nil, !(input.text ?? "").utf8.elementsEqual(snapshot.draft.utf8) {
            input.text = snapshot.draft
        }
        placeholder.isHidden = input.text?.isEmpty == false
        canSendDraft = snapshot.canSend
        validationLabel.text = snapshot.validationMessage
        validationLabel.isHidden = snapshot.validationMessage == nil
        updateSendState()
    }

    func textViewDidChange(_ textView: UITextView) {
        onDraftChange?(textView.text ?? "")
        updateSendState()
    }

    private func updateSendState() {
        sendButton.isEnabled = canSendDraft && input.markedTextRange == nil
        updateAppearance()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        inputHeight?.constant = preferredInputHeight
        updateAppearance()
    }

    private var preferredInputHeight: CGFloat {
        ceil(max(50, 2 * (input.font?.lineHeight ?? 20) + 12))
    }

    private func configureViews() {
        backgroundColor = ChatStyle.canvas
        pill.backgroundColor = ChatStyle.composerSurface
        pill.layer.cornerRadius = 26
        pill.layer.borderWidth = 1

        input.backgroundColor = .clear
        input.textColor = ChatStyle.textPrimary
        input.font = .preferredFont(forTextStyle: .body)
        input.adjustsFontForContentSizeCategory = true
        input.textContainerInset = UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        input.textContainer.lineFragmentPadding = 0
        input.accessibilityLabel = "Message"
        input.delegate = self

        placeholder.text = "Message…"
        placeholder.textColor = ChatStyle.placeholder
        placeholder.font = .preferredFont(forTextStyle: .body)
        placeholder.adjustsFontForContentSizeCategory = true
        placeholder.isAccessibilityElement = false
        placeholder.isUserInteractionEnabled = false

        sendCircle.layer.cornerRadius = 18
        sendCircle.isUserInteractionEnabled = false
        sendButton.accessibilityLabel = "Send message"
        sendButton.isEnabled = false
        if #available(iOS 13.0, *) {
            let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            sendButton.setImage(UIImage(systemName: "arrow.up", withConfiguration: config), for: .normal)
        } else {
            sendButton.setTitle("↑", for: .normal)
            sendButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        }
        sendButton.addTarget(self, action: #selector(send), for: .touchUpInside)

        validationLabel.font = .preferredFont(forTextStyle: .caption1)
        validationLabel.adjustsFontForContentSizeCategory = true
        validationLabel.textColor = ChatStyle.errorText
        validationLabel.numberOfLines = 0
        validationLabel.isHidden = true
    }

    private func installConstraints() {
        let stack = UIStackView(arrangedSubviews: [validationLabel, pill])
        stack.axis = .vertical
        stack.spacing = 4
        addSubview(stack)
        pill.addSubview(input)
        pill.addSubview(placeholder)
        pill.addSubview(sendCircle)
        pill.addSubview(sendButton)
        for view in [stack, input, placeholder, sendButton, sendCircle] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }

        let inputHeight = input.heightAnchor.constraint(equalToConstant: preferredInputHeight)
        self.inputHeight = inputHeight
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            input.topAnchor.constraint(equalTo: pill.topAnchor, constant: 2),
            input.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -2),
            input.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 16),
            input.trailingAnchor.constraint(equalTo: sendButton.leadingAnchor, constant: -4),
            inputHeight,
            placeholder.leadingAnchor.constraint(equalTo: input.leadingAnchor),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: input.trailingAnchor),
            placeholder.topAnchor.constraint(equalTo: input.topAnchor, constant: input.textContainerInset.top),
            sendButton.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -4),
            sendButton.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant: 44),
            sendButton.heightAnchor.constraint(equalToConstant: 44),
            sendCircle.centerXAnchor.constraint(equalTo: sendButton.centerXAnchor),
            sendCircle.centerYAnchor.constraint(equalTo: sendButton.centerYAnchor),
            sendCircle.widthAnchor.constraint(equalToConstant: 36),
            sendCircle.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func updateAppearance() {
        if #available(iOS 13.0, *) {
            pill.layer.borderColor = ChatStyle.composerBorder.resolvedColor(with: traitCollection).cgColor
        } else {
            pill.layer.borderColor = ChatStyle.composerBorder.cgColor
        }
        sendCircle.backgroundColor = sendButton.isEnabled ? ChatStyle.actionFill : ChatStyle.disabledFill
        let glyph = sendButton.isEnabled ? ChatStyle.actionGlyph : ChatStyle.disabledGlyph
        sendButton.tintColor = glyph
        sendButton.setTitleColor(glyph, for: .normal)
        sendButton.setTitleColor(ChatStyle.disabledGlyph, for: .disabled)
    }

    @objc private func send() {
        guard sendButton.isEnabled, input.markedTextRange == nil else { return }
        onSend?()
    }
}
