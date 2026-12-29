// BoundedParallel, the helper heavy tests fan out with (every iteration once, on no more workers than the
// run declared processors and never more than cores minus 2, utility priority)

import Foundation
import Testing

@testable import PraiseLineup

/// Intent (SCR-1577, the freeze): "run its parallel work at utility priority on at most the core count minus 2"; and the chart fit test
/// "uses no more processors than the run declared to the Mac's line (4 by default)".
struct BoundedParallelTests {
    /// Each worker's first iteration holds until `meet` workers are inside, then for a short window in which a worker beyond `meet`
    /// would arrive. So `peak` and `threads` are the number of workers that really ran, and exceed `meet` when `perform` starts too many workers that each get an iteration.
    private final class Probe: @unchecked Sendable {
        private let condition = NSCondition()
        private let meet: Int
        private var running = 0
        private(set) var peak = 0
        private(set) var threads = Set<mach_port_t>()
        private(set) var qos = Set<UInt32>()
        private(set) var seen: [Int] = []
        init(meet: Int) { self.meet = meet }
        func run(_ index: Int) {
            condition.lock()
            defer { condition.unlock() }
            seen.append(index)
            qos.insert(qos_class_self().rawValue)
            guard threads.insert(pthread_mach_thread_np(pthread_self())).inserted else { return }
            running += 1
            peak = max(peak, running)
            condition.broadcast()
            while threads.count < meet, condition.wait(until: Date(timeIntervalSinceNow: 10)) {}
            let window = Date(timeIntervalSinceNow: 0.3)
            while threads.count <= meet, condition.wait(until: window) {}
            running -= 1
        }
    }

    @Test(
        arguments: [
            (12, "4", 4), (12, "2", 2), (12, "8", 8), (12, "12", 10), (10, "12", 8), (12, nil, 4), (12, "", 4), (5, nil, 3), (3, "4", 1), (2, "4", 1),
            (1, nil, 1),
        ] as [(Int, String?, Int)])
    func theWidthIsWhatTheRunDeclaredOrFourAndLeavesTwoCoresButNeverUnderOne(cores: Int, declared: String?, width: Int) {
        #expect(BoundedParallel.width(cores: cores, declared: declared) == width)
    }

    /// The chart fit test names no width, so this is the limit it runs under, read from this very run's environment.
    @Test func aCallThatNamesNoWidthRunsOnNoMoreWorkersThanThisRunDeclared() {
        let limit = ProcessInfo.processInfo.environment["PL_TEST_PROCESSORS"].flatMap(Int.init) ?? 4
        let probe = Probe(meet: min(limit, BoundedParallel.width()))
        BoundedParallel.perform(iterations: 64, probe.run)
        #expect(probe.seen.sorted() == Array(0..<64))
        #expect(probe.threads.count <= limit)
    }

    @Test func everyIterationRunsOnceAtUtilityPriorityOnNoMoreWorkersThanTheWidth() {
        let probe = Probe(meet: 3)
        BoundedParallel.perform(iterations: 64, width: 3, probe.run)
        #expect(probe.seen.sorted() == Array(0..<64))
        #expect(probe.peak == 3)
        #expect(probe.threads.count == 3)
        #expect(probe.qos == [QOS_CLASS_UTILITY.rawValue])
    }

    @Test func fewerIterationsThanTheWidthAllRunAtOnce() {
        let probe = Probe(meet: 2)
        BoundedParallel.perform(iterations: 2, width: 8, probe.run)
        #expect(probe.seen.sorted() == [0, 1])
        #expect(probe.peak == 2)
        #expect(probe.threads.count == 2)
    }

    @Test func noIterationsRunsNothing() {
        let probe = Probe(meet: 0)
        BoundedParallel.perform(iterations: 0, probe.run)
        #expect(probe.seen.isEmpty)
    }
}
