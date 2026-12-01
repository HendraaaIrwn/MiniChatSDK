import UIKit

final class ChatViewController: UIViewController {
    private enum Viewport {
        case latest
        case history(IndexPath, clippedHeight: CGFloat)
    }

    let url: URL
    let viewModel: ChatViewModel?
    let tableView = UITableView(frame: .zero, style: .plain)

    private let sessionLifecycle: ChatSessionLifecycle?
    private let inputBar = ChatInputBar()
    private let connectionView = ChatConnectionView()
    private let connectionPanel = UIScrollView()
    private let emptyStateView = ChatEmptyStateView()
    private let sizingCell = MessageCell(style: .default, reuseIdentifier: nil)
    private var rowHeights: [Int: CGFloat] = [:]
    private var measuredWidth: CGFloat = 0
    private var inputBottomConstraint: NSLayoutConstraint?
    private var regularContentConstraints: [NSLayoutConstraint] = []
    private var compactContentConstraints: [NSLayoutConstraint] = []
    private var usesCompactComposer = false
    private var keyboardFrame: CGRect?
    private var pendingViewport: Viewport?
    private var isViewportUpdateScheduled = false
    private var isTransitioningSize = false
    private var messages: [ChatMessage] = []
    private var validationMessage: String?

    init(url: URL, viewModel: ChatViewModel?) {
        self.url = url
        self.viewModel = viewModel
        sessionLifecycle = viewModel.map { ChatSessionLifecycle(viewModel: $0) }
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "MiniChat"
        view.backgroundColor = ChatStyle.canvas
        tableView.backgroundColor = ChatStyle.canvas
        tableView.separatorStyle = .none
        // Measure with the cell's own constraints so UIKit does not correct estimated offsets.
        tableView.estimatedRowHeight = 0
        tableView.keyboardDismissMode = .onDrag
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(MessageCell.self, forCellReuseIdentifier: MessageCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        setupContentLayout()

        if let viewModel {
            viewModel.onSnapshot = { [weak self] snapshot in self?.render(snapshot) }
            sessionLifecycle?.onClose = { [weak self] in self?.detachChatControls() }
            render(viewModel.snapshot)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sessionLifecycle?.appear(in: view.window)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionLifecycle?.willDisappear(self)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        sessionLifecycle?.didDisappear()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent == nil {
            sessionLifecycle?.removed(self)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if measuredWidth != tableView.bounds.width {
            rememberViewport()
            measuredWidth = tableView.bounds.width
            sizingCell.applyTextStyle(for: tableView.traitCollection)
            rowHeights.removeAll()
            tableView.reloadData()
        }
        if let inputBottomConstraint, inputBottomConstraint.constant != -keyboardLift {
            inputBottomConstraint.constant = -keyboardLift
            view.setNeedsLayout()
        }
        updateComposerLayout(keyboardLift: keyboardLift)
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
        guard isViewLoaded,
              previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
        else { return }

        rememberViewport()
        sizingCell.applyTextStyle(for: traitCollection)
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

    private func updateKeyboard(_ notification: Notification) {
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
        updateComposerLayout(keyboardLift: lift)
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
    func detachChatControls() {
        inputBar.onDraftChange = nil
        inputBar.onSend = nil
        connectionView.onRetry = nil
    }

    func setupContentLayout() {
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            tableView.heightAnchor.constraint(greaterThanOrEqualToConstant: 0)
        ])
        guard let viewModel else {
            tableView.topAnchor.constraint(equalTo: safeArea.topAnchor).isActive = true
            tableView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor).isActive = true
            return
        }

        bindChatControls(to: viewModel)
        for child in [inputBar, connectionPanel] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        connectionView.translatesAutoresizingMaskIntoConstraints = false
        connectionPanel.addSubview(connectionView)
        connectionPanel.isScrollEnabled = false
        connectionPanel.contentInsetAdjustmentBehavior = .never
        let content = connectionPanel.contentLayoutGuide
        let bottom = inputBar.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)
        inputBottomConstraint = bottom
        NSLayoutConstraint.activate([
            connectionView.topAnchor.constraint(equalTo: content.topAnchor),
            connectionView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            connectionView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            connectionView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            connectionView.widthAnchor.constraint(equalTo: connectionPanel.frameLayoutGuide.widthAnchor),
            connectionPanel.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            inputBar.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: inputBar.topAnchor),
            bottom
        ])

        regularContentConstraints = [
            connectionPanel.topAnchor.constraint(equalTo: safeArea.topAnchor),
            connectionPanel.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            connectionPanel.heightAnchor.constraint(equalTo: connectionView.heightAnchor),
            tableView.topAnchor.constraint(equalTo: connectionPanel.bottomAnchor),
            inputBar.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor)
        ]
        compactContentConstraints = [
            connectionPanel.topAnchor.constraint(equalTo: inputBar.topAnchor),
            connectionPanel.bottomAnchor.constraint(equalTo: inputBar.bottomAnchor),
            connectionPanel.widthAnchor.constraint(equalTo: safeArea.widthAnchor, multiplier: 0.4),
            tableView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            inputBar.leadingAnchor.constraint(equalTo: connectionPanel.trailingAnchor)
        ]
        NSLayoutConstraint.activate(regularContentConstraints)
    }

    func bindChatControls(to viewModel: ChatViewModel) {
        inputBar.onDraftChange = { [weak viewModel] draft in viewModel?.updateDraft(draft) }
        inputBar.onSend = { [weak self, weak viewModel] in
            guard let self, let viewModel else { return }
            viewModel.send()
            if usesCompactComposer, viewModel.snapshot.draft.isEmpty {
                inputBar.endEditing(true)
            }
        }
        connectionView.onRetry = { [weak viewModel] in viewModel?.retry() }
        sessionLifecycle?.onKeyboardChange = { [weak self] notification in self?.updateKeyboard(notification) }
    }

    func updateComposerLayout(keyboardLift: CGFloat) {
        let compact = traitCollection.verticalSizeClass == .compact && keyboardLift > 0 &&
            traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        guard usesCompactComposer != compact, inputBottomConstraint != nil else { return }

        rememberViewport()
        NSLayoutConstraint.deactivate(usesCompactComposer ? compactContentConstraints : regularContentConstraints)
        usesCompactComposer = compact
        NSLayoutConstraint.activate(compact ? compactContentConstraints : regularContentConstraints)
        connectionPanel.isScrollEnabled = compact
        if !compact {
            connectionPanel.setContentOffset(.zero, animated: false)
        }
        inputBar.usesCompactSpacing = compact
        connectionView.renderDraftValidation(compact ? validationMessage : nil)
    }

    func renderConnection(_ snapshot: ChatSnapshot) {
        connectionView.render(snapshot)
        connectionView.renderDraftValidation(usesCompactComposer ? snapshot.validationMessage : nil)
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
