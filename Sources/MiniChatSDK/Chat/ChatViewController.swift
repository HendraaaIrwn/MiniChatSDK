import UIKit

final class ChatViewController: UIViewController {
    private enum Viewport {
        case latest
        case history(IndexPath, clippedHeight: CGFloat)
    }

    let url: URL
    let viewModel: ChatViewModel?
    let tableView = UITableView(frame: .zero, style: .plain)

    private let inputBar = ChatInputBar()
    private let connectionView = ChatConnectionView()
    private let emptyStateView = ChatEmptyStateView()
    private var sizingCell = MessageCell(style: .default, reuseIdentifier: nil)
    private var rowHeights: [Int: CGFloat] = [:]
    private var measuredWidth: CGFloat = 0
    private var inputBottomConstraint: NSLayoutConstraint?
    private var keyboardFrame: CGRect?
    private var pendingViewport: Viewport?
    private var isViewportUpdateScheduled = false
    private var isTransitioningSize = false
    private var messages: [ChatMessage] = []
    private var validationMessage: String?
    private var didStart = false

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
        // Measure with the cell's own constraints so UIKit does not correct estimated offsets.
        tableView.estimatedRowHeight = 0
        tableView.keyboardDismissMode = .onDrag
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(MessageCell.self, forCellReuseIdentifier: MessageCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        let safeArea = view.safeAreaLayoutGuide
        let tableTop = viewModel.map { setupConnectionView(for: $0) } ?? safeArea.topAnchor
        let tableBottom = viewModel.map { setupComposer(for: $0) } ?? safeArea.bottomAnchor
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: tableTop),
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
        if measuredWidth != tableView.bounds.width {
            rememberViewport()
            measuredWidth = tableView.bounds.width
            rowHeights.removeAll()
            tableView.reloadData()
        }
        if let inputBottomConstraint, inputBottomConstraint.constant != -keyboardLift {
            inputBottomConstraint.constant = -keyboardLift
            view.setNeedsLayout()
        }
        scheduleViewportUpdate()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        rememberViewport()
        super.viewWillTransition(to: size, with: coordinator)

        isTransitioningSize = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            guard let self else { return }
            isTransitioningSize = false
            scheduleViewportUpdate()
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
        else { return }

        rememberViewport()
        sizingCell = MessageCell(style: .default, reuseIdentifier: nil)
        rowHeights.removeAll()
        tableView.reloadData()
    }

    private func rememberViewport() {
        guard pendingViewport == nil, !messages.isEmpty, !tableView.isDragging, !tableView.isDecelerating
        else { return }

        let lastRow = IndexPath(row: messages.count - 1, section: 0)
        let bounds = tableView.bounds
        if tableView.rectForRow(at: lastRow).maxY - bounds.maxY <= 80 {
            pendingViewport = .latest
        } else if let firstRow = tableView.indexPathsForVisibleRows?.first {
            let clippedHeight = max(0, bounds.minY - tableView.rectForRow(at: firstRow).minY)
            pendingViewport = .history(firstRow, clippedHeight: clippedHeight)
        }
    }

    private func scheduleViewportUpdate() {
        guard pendingViewport != nil,
              tableView.bounds.height > 0, !isViewportUpdateScheduled, !isTransitioningSize
        else { return }

        isViewportUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            view.layoutIfNeeded()
            tableView.layoutIfNeeded()
            restoreViewport()
            isViewportUpdateScheduled = false
        }
    }

    private func restoreViewport() {
        guard !isTransitioningSize else { return }

        let viewport = pendingViewport
        pendingViewport = nil
        switch viewport {
        case .latest where !messages.isEmpty:
            let lastRow = IndexPath(row: messages.count - 1, section: 0)
            tableView.scrollToRow(at: lastRow, at: .bottom, animated: false)
        case let .history(row, clippedHeight) where messages.indices.contains(row.row):
            let rect = tableView.rectForRow(at: row)
            var viewport = tableView.bounds
            viewport.origin.y = rect.minY + min(clippedHeight, max(0, rect.height - 1))
            if abs(viewport.minY - tableView.bounds.minY) > 1 {
                tableView.scrollRectToVisible(viewport, animated: false)
            }
        default:
            break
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

    private func setupConnectionView(for viewModel: ChatViewModel) -> NSLayoutYAxisAnchor {
        connectionView.onRetry = { [weak viewModel] in viewModel?.retry() }
        connectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(connectionView)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            connectionView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            connectionView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            connectionView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor)
        ])
        return connectionView.bottomAnchor
    }

    @objc private func updateKeyboard(_ notification: Notification) {
        guard let screen = view.window?.screen, let inputBottomConstraint,
              let info = notification.userInfo, inputBar.isEditing || keyboardFrame != nil
        else { return }
        if let keyboardScreen = notification.object as? UIScreen, keyboardScreen !== screen {
            return
        }

        keyboardFrame = notification.name == UIResponder.keyboardWillHideNotification
            ? nil : (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue

        let lift = keyboardLift
        guard inputBottomConstraint.constant != -lift else { return }
        rememberViewport()
        inputBottomConstraint.constant = -lift
        let duration = (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
        let curve = (info[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.uintValue ?? 0
        let options: UIView.AnimationOptions = [.beginFromCurrentState, .init(rawValue: curve << 16)]
        UIView.animate(withDuration: duration, delay: 0, options: options) {
            self.view.layoutIfNeeded()
            self.tableView.layoutIfNeeded()
            self.restoreViewport()
        }
    }

    private var keyboardLift: CGFloat {
        guard let keyboardFrame, let screen = view.window?.screen else { return 0 }

        let overlap = view.bounds.intersection(view.convert(keyboardFrame, from: screen.coordinateSpace))
        guard !overlap.isNull, overlap.maxY >= view.bounds.maxY else { return 0 }
        return max(0, overlap.height - view.safeAreaInsets.bottom)
    }

    private func render(_ snapshot: ChatSnapshot) {
        let messagesChanged = messages != snapshot.messages
        let connectionChanged = connectionView.state != snapshot.connection ||
            connectionView.notice != snapshot.nonfatalError
        if messagesChanged || validationMessage != snapshot.validationMessage || connectionChanged {
            rememberViewport()
        }
        validationMessage = snapshot.validationMessage
        inputBar.render(snapshot)
        renderConnection(snapshot)
        guard messagesChanged else {
            scheduleViewportUpdate()
            return
        }

        let previousCount = messages.count
        let appended = snapshot.messages.dropFirst(previousCount)
        if previousCount == 0 || appended.contains(where: { message in
            if case .outgoing = message.kind {
                return true
            }
            return false
        }) {
            pendingViewport = .latest
        }
        let changedRows = zip(messages, snapshot.messages).enumerated().compactMap { index, pair in
            pair.0 == pair.1 ? nil : IndexPath(row: index, section: 0)
        }
        for row in changedRows {
            rowHeights.removeValue(forKey: row.row)
        }
        messages = snapshot.messages
        if previousCount == 0 || previousCount > messages.count {
            rowHeights.removeAll()
            tableView.reloadData()
        } else {
            let insertedRows = (previousCount ..< messages.count).map { IndexPath(row: $0, section: 0) }
            UIView.performWithoutAnimation {
                tableView.performBatchUpdates {
                    tableView.reloadRows(at: changedRows, with: .none)
                    tableView.insertRows(at: insertedRows, with: .none)
                }
            }
        }
        view.setNeedsLayout()
    }
}

private extension ChatViewController {
    func renderConnection(_ snapshot: ChatSnapshot) {
        connectionView.render(snapshot)
        let showsEmptyState = snapshot.connection == .connected && snapshot.messages.isEmpty
        if showsEmptyState != (tableView.backgroundView != nil) {
            tableView.backgroundView = showsEmptyState ? emptyStateView : nil
        }
    }
}

extension ChatViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        let width = tableView.bounds.width
        guard width > 0, width == measuredWidth else { return 60 }

        if let height = rowHeights[indexPath.row] {
            return height
        }
        sizingCell.configure(with: messages[indexPath.row])
        let height = sizingCell.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        let scale = max(1, tableView.traitCollection.displayScale)
        let measuredHeight = ceil(height * scale) / scale
        rowHeights[indexPath.row] = measuredHeight
        return measuredHeight
    }

    func scrollViewWillBeginDragging(_: UIScrollView) {
        pendingViewport = nil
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
