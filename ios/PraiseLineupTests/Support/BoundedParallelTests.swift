// BoundedParallel, the helper heavy tests fan out with (every iteration once, at most cores minus 2 at a time, utility priority)

import Foundation
import Testing

@testable import PraiseLineup

/// Intent (SCR-1577, the freeze): "run its parallel work at utility priority on at most the core count minus 2".
struct BoundedParallelTests {
    /// Records, from inside the workers, how many run at once and at what priority. The first `meet` workers wait for each other,
    /// so the peak is the width itself and not a matter of timing.
    private final class Probe: @unchecked Sendable {
        private let condition = NSCondition()
        private let meet: Int
        private var running = 0
        private var arrived = 0
        private(set) var peak = 0
        private(set) var qos = Set<UInt32>()
        private(set) var seen: [Int] = []
        init(meet: Int) { self.meet = meet }
        func run(_ index: Int) {
            condition.lock()
            running += 1
            arrived += 1
            peak = max(peak, running)
            qos.insert(qos_class_self().rawValue)
            seen.append(index)
            condition.broadcast()
            while arrived < meet, condition.wait(until: Date(timeIntervalSinceNow: 10)) {}
            running -= 1
            condition.unlock()
        }
    }

    @Test(arguments: [(12, 10), (10, 8), (3, 1), (2, 1), (1, 1)])
    func theWidthIsTheCoreCountMinusTwoAndNeverUnderOne(cores: Int, width: Int) {
        #expect(BoundedParallel.width(cores: cores) == width)
    }

    @Test func everyIterationRunsOnceAtUtilityPriorityOnExactlyTheWidth() {
        let probe = Probe(meet: 3)
        BoundedParallel.perform(iterations: 64, width: 3, probe.run)
        #expect(probe.seen.sorted() == Array(0..<64))
        #expect(probe.peak == 3)
        #expect(probe.qos == [QOS_CLASS_UTILITY.rawValue])
    }

    @Test func fewerIterationsThanTheWidthStartOneWorkerEach() {
        let probe = Probe(meet: 2)
        BoundedParallel.perform(iterations: 2, width: 8, probe.run)
        #expect(probe.seen.sorted() == [0, 1])
        #expect(probe.peak == 2)
    }

    @Test func noIterationsRunsNothing() {
        let probe = Probe(meet: 0)
        BoundedParallel.perform(iterations: 0, probe.run)
        #expect(probe.seen.isEmpty)
    }
}
