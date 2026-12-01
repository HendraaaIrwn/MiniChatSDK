import Foundation
@testable import MiniChatSDK

@MainActor
final class FakeScheduler: Scheduler {
    struct Job {
        let deadline: TimeInterval
        let action: @MainActor () -> Void
        var cancelled = false
        var fired = false
    }

    private(set) var jobs: [Job] = []
    private var now: TimeInterval = 0

    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> CancelScheduledWork {
        let index = jobs.count
        jobs.append(Job(deadline: now + delay, action: action))
        return { [weak self] in self?.jobs[index].cancelled = true }
    }

    func advance(by elapsed: TimeInterval) {
        let target = now + elapsed
        while let index = jobs.indices.filter({
            !jobs[$0].cancelled && !jobs[$0].fired && jobs[$0].deadline <= target
        }).min(by: { jobs[$0].deadline < jobs[$1].deadline }) {
            now = jobs[index].deadline
            jobs[index].fired = true
            jobs[index].action()
        }
        now = target
    }

    func fireCapturedJob(at index: Int) {
        jobs[index].action()
    }
}
