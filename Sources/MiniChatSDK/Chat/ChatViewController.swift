import UIKit

final class ChatViewController: UIViewController {
    let url: URL
    let viewModel: ChatViewModel?
    let tableView = UITableView(frame: .zero, style: .plain)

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

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "MiniChat"
        view.backgroundColor = ChatStyle.canvas
        tableView.backgroundColor = ChatStyle.canvas
        tableView.separatorStyle = .none
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 60
        tableView.dataSource = self
        tableView.register(MessageCell.self, forCellReuseIdentifier: MessageCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: safeArea.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor)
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
        guard !didScrollToInitialMessage, !messages.isEmpty, tableView.bounds.height > 0 else { return }

        didScrollToInitialMessage = true
        tableView.layoutIfNeeded()
        tableView.scrollToRow(at: IndexPath(row: messages.count - 1, section: 0), at: .bottom, animated: false)
    }

    private func render(_ snapshot: ChatSnapshot) {
        guard messages != snapshot.messages else { return }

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
