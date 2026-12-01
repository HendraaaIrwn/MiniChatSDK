import UIKit

@MainActor
final class ChatSessionLifecycle: NSObject {
    private enum Phase {
        case waiting, active, suspended, closed
    }

    private let viewModel: ChatViewModel
    private var phase = Phase.waiting
    private var closeOnDisappearance = false
    private var observedNotifications: [Notification.Name] = []
    var onClose: (() -> Void)?
    var onKeyboardChange: ((Notification) -> Void)?

    init(viewModel: ChatViewModel) {
        self.viewModel = viewModel
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        guard phase != .closed else { return }
        DispatchQueue.main.async { [viewModel] in viewModel.stop() }
    }

    func appear(in window: UIWindow?) {
        closeOnDisappearance = false
        guard phase == .waiting else { return }

        phase = .active
        observeLifecycle(in: window)
        viewModel.start()
    }

    func willDisappear(_ controller: UIViewController) {
        let hierarchy = sequence(first: controller, next: { $0.parent })
        guard hierarchy.contains(where: { $0.isMovingFromParent || $0.isBeingDismissed }) else { return }

        closeOnDisappearance = !closeAfterTransition(controller.transitionCoordinator)
    }

    func didDisappear() {
        if closeOnDisappearance {
            close()
        }
    }

    func removed(_ controller: UIViewController) {
        guard phase == .active || phase == .suspended else { return }

        // A controller removed from an offscreen navigation stack may not receive appearance callbacks.
        if !closeAfterTransition(controller.transitionCoordinator) {
            close()
        }
    }

    private func closeAfterTransition(_ coordinator: UIViewControllerTransitionCoordinator?) -> Bool {
        coordinator?.animate(alongsideTransition: nil) { [weak self] context in
            if !context.isCancelled {
                self?.close()
            }
        } ?? false
    }

    private func observeLifecycle(in window: UIWindow?) {
        if #available(iOS 13.0, *), let scene = window?.windowScene {
            observe(UIScene.didEnterBackgroundNotification, selector: #selector(background), object: scene)
            observe(UIScene.willEnterForegroundNotification, selector: #selector(foreground), object: scene)
        } else {
            observe(UIApplication.didEnterBackgroundNotification, selector: #selector(background))
            observe(UIApplication.willEnterForegroundNotification, selector: #selector(foreground))
        }
        observe(UIResponder.keyboardWillChangeFrameNotification, selector: #selector(keyboardChanged(_:)))
        observe(UIResponder.keyboardWillHideNotification, selector: #selector(keyboardChanged(_:)))
    }

    private func observe(_ name: Notification.Name, selector: Selector, object: Any? = nil) {
        observedNotifications.append(name)
        NotificationCenter.default.addObserver(self, selector: selector, name: name, object: object)
    }

    @objc private func keyboardChanged(_ notification: Notification) {
        onKeyboardChange?(notification)
    }

    @objc private func background() {
        guard phase == .active else { return }

        phase = .suspended
        viewModel.suspend()
    }

    @objc private func foreground() {
        guard phase == .suspended else { return }

        phase = .active
        viewModel.resume()
    }

    private func close() {
        guard phase != .closed else { return }

        phase = .closed
        for name in observedNotifications {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        observedNotifications.removeAll()
        onKeyboardChange = nil
        viewModel.onSnapshot = nil
        viewModel.stop()
        onClose?()
        onClose = nil
    }
}
