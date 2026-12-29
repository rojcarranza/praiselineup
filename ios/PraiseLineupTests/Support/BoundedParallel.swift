import Foundation

/// Runs independent iterations at once on no more processors than the run declared to the Mac's line.
///
/// `DispatchQueue.concurrentPerform` starts one worker per core at the caller's priority (user-interactive under a test run), so a heavy
/// fit test held all 12 cores of a Mac for 40 minutes and froze it (SCR-1577). At the core count minus 2 it still took over 6 cores in a
/// run that had declared 4, so runs the line had let in beside it went short. This runs at utility priority on at most as many workers as
/// `task_simulator.sh run --processors` declared, which reaches the tests as `PL_TEST_PROCESSORS`; 4, the unit test command's own figure
/// (AGENTS.md, "Build and test"), when the run declared none; never more than the core count minus 2, and always at least one.
/// Each iteration runs once; `body` is called from several threads.
enum BoundedParallel {
    static func width(
        cores: Int = ProcessInfo.processInfo.activeProcessorCount,
        declared: String? = ProcessInfo.processInfo.environment["PL_TEST_PROCESSORS"]
    ) -> Int {
        max(1, min(cores - 2, declared.flatMap(Int.init) ?? 4))
    }

    static func perform(iterations: Int, width: Int = BoundedParallel.width(), _ body: (Int) -> Void) {
        guard iterations > 0 else { return }
        let next = NextIndex(limit: iterations)
        let queue = DispatchQueue(label: "PraiseLineupTests.BoundedParallel", qos: .utility, attributes: .concurrent)
        let group = DispatchGroup()
        // `group.wait()` returns only after every worker is done, so `body` never outlives this call, as with concurrentPerform.
        withoutActuallyEscaping(body) { body in
            for _ in 0..<max(1, min(width, iterations)) {
                queue.async(group: group, qos: .utility) {
                    while let index = next.take() { body(index) }
                }
            }
            group.wait()
        }
    }

    private final class NextIndex: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        private let limit: Int
        init(limit: Int) { self.limit = limit }
        func take() -> Int? {
            lock.lock()
            defer { lock.unlock() }
            guard value < limit else { return nil }
            defer { value += 1 }
            return value
        }
    }
}
