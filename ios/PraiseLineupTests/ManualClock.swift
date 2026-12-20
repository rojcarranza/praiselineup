import Foundation

@testable import PraiseLineup

/// An `AppClock` that only moves when a test says so (PLS-49, PLS-71 and PLS-124 all waited on a real clock on a busy Mac). A sleeper
/// resumes when `advance(by:)` reaches its time, or throws when its task is cancelled, as the real clock's sleep does.
final class ManualClock: AppClock, @unchecked Sendable {
    private struct Sleeper {
        var deadline: Duration
        var wake: CheckedContinuation<Void, Error>
    }
    private struct Waiter {
        var count: Int
        var wake: CheckedContinuation<Void, Never>
    }

    private let lock = NSLock()
    private var current: Duration = .zero
    private var sleepers: [UUID: Sleeper] = [:]
    private var waiters: [Waiter] = []

    var now: Duration { lock.withLock { current } }
    var sleeping: Int { lock.withLock { sleepers.count } }

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (wake: CheckedContinuation<Void, Error>) in
                lock.lock()
                if Task.isCancelled {
                    lock.unlock()
                    wake.resume(throwing: CancellationError())
                } else if duration <= .zero {
                    lock.unlock()
                    wake.resume()
                } else {
                    sleepers[id] = Sleeper(deadline: current + duration, wake: wake)
                    let ready = waiters.filter { $0.count <= sleepers.count }
                    waiters.removeAll { $0.count <= sleepers.count }
                    lock.unlock()
                    for sleeper in ready { sleeper.wake.resume() }
                }
            }
        } onCancel: {
            let sleeper = lock.withLock { sleepers.removeValue(forKey: id) }
            sleeper?.wake.resume(throwing: CancellationError())
        }
    }

    /// Moves time forward and wakes every sleeper whose time has come, earliest first.
    func advance(by duration: Duration) {
        let due = lock.withLock { () -> [Sleeper] in
            current += duration
            let ids = sleepers.filter { $0.value.deadline <= current }.sorted { $0.value.deadline < $1.value.deadline }.map(\.key)
            return ids.compactMap { sleepers.removeValue(forKey: $0) }
        }
        for sleeper in due { sleeper.wake.resume() }
    }

    /// Returns once at least `count` tasks are asleep on this clock, without waiting on real time.
    func untilSleeping(_ count: Int = 1) async {
        await withCheckedContinuation { (wake: CheckedContinuation<Void, Never>) in
            lock.lock()
            if sleepers.count >= count {
                lock.unlock()
                wake.resume()
            } else {
                waiters.append(Waiter(count: count, wake: wake))
                lock.unlock()
            }
        }
    }
}
