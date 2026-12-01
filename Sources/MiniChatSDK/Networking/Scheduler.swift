import Foundation

typealias CancelScheduledWork = @MainActor () -> Void

@MainActor
protocol Scheduler {
    /// Enqueues one main-queue action without invoking it inline.
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> CancelScheduledWork
}

struct MainQueueScheduler: Scheduler {
    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> CancelScheduledWork {
        let work = DispatchWorkItem { action() }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return work.cancel
    }
}
