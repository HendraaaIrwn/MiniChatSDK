import UIKit

final class ChatViewController: UIViewController {
    let url: URL
    let viewModel: ChatViewModel?
    let tableView = UITableView(frame: .zero, style: .plain)

    private let inputBar = ChatInputBar()
    private var inputBottomConstraint: NSLayoutConstraint?
    private var scrollToNewOutgoing = false
    private var messages: [ChatMessage] = []
    private var didStart = false
    private var didScrollToInitialMessage = false

    init(url: URL, viewModel: ChatViewModel?) {
        self.url = url
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "MiniChat"
        view.backgroundColor = ChatStyle.canvas
        tableView.backgroundColor = ChatStyle.canvas
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 60
        tableView.keyboardDismissMode = .onDrag
        tableView.dataSource = self
        tableView.register(MessageCell.self, forCellReuseIdentifier: MessageCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        let safeArea = view.safeAreaLayoutGuide
        let tableBottom = viewModel.map { setupComposer(for: $0) } ?? safeArea.bottomAnchor
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: tableBottom)
        ])

        if let viewModel {
            viewModel.onSnapshot = { [weak self] snapshot in self?.render(snapshot) }
            render(viewModel.snapshot)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStart else { return }

        didStart = true
        viewModel?.start()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard scrollToNewOutgoing || !didScrollToInitialMessage,
              !messages.isEmpty, tableView.bounds.height > 0
        else { return }

        let shouldAnimate = scrollToNewOutgoing && didScrollToInitialMessage
        scrollToNewOutgoing = false
        didScrollToInitialMessage = true
        // Let the table settle its self-sizing rows after the controller's layout pass.
        DispatchQueue.main.async { [weak self] in
            guard let self, !messages.isEmpty else { return }
            tableView.layoutIfNeeded()
            let lastRow = IndexPath(row: messages.count - 1, section: 0)
            tableView.scrollToRow(at: lastRow, at: .bottom, animated: shouldAnimate)
        }
    }

    private func setupComposer(for viewModel: ChatViewModel) -> NSLayoutYAxisAnchor {
        inputBar.onDraftChange = { [weak viewModel] draft in viewModel?.updateDraft(draft) }
        inputBar.onSend = { [weak viewModel] in viewModel?.send() }
        inputBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(inputBar)

        let safeArea = view.safeAreaLayoutGuide
        let bottom = inputBar.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)
        inputBottomConstraint = bottom
        NSLayoutConstraint.activate([
            inputBar.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            bottom
        ])

        let center = NotificationCenter.default
        for name in [UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardWillHideNotification] {
            center.addObserver(self, selector: #selector(updateKeyboard(_:)), name: name, object: nil)
        }
        return inputBar.topAnchor
    }

    @objc private func updateKeyboard(_ notification: Notification) {
        guard let screen = view.window?.screen, let inputBottomConstraint,
              let info = notification.userInfo
        else { return }
        if let keyboardScreen = notification.object as? UIScreen, keyboardScreen !== screen {
            return
        }

        var lift: CGFloat = 0
        let frame = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        if notification.name != UIResponder.keyboardWillHideNotification, let frame {
            let overlap = view.bounds.intersection(view.convert(frame, from: screen.coordinateSpace))
            if !overlap.isNull, overlap.maxY >= view.bounds.maxY {
                lift = max(0, overlap.height - view.safeAreaInsets.bottom)
            }
        }

        guard inputBottomConstraint.constant != -lift else { return }
        inputBottomConstraint.constant = -lift
        let duration = (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
        let curve = (info[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.uintValue ?? 0
        let options: UIView.AnimationOptions = [.beginFromCurrentState, .init(rawValue: curve << 16)]
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.view.layoutIfNeeded()
        }
    }

    private func render(_ snapshot: ChatSnapshot) {
        inputBar.render(snapshot)
        guard messages != snapshot.messages else { return }

        if snapshot.messages.dropFirst(messages.count).contains(where: { message in
            if case .outgoing = message.kind {
                return true
            }
            return false
        }) {
            scrollToNewOutgoing = true
        }
        messages = snapshot.messages
        tableView.reloadData()
        view.setNeedsLayout()
    }
}

extension ChatViewController: UITableViewDataSource {
    func tableView(_: UITableView, numberOfRowsInSection _: Int) -> Int {
        messages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: MessageCell.reuseIdentifier, for: indexPath)
        (cell as? MessageCell)?.configure(with: messages[indexPath.row])
        return cell
    }
}
