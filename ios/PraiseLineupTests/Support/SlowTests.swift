import XCTest

/// Intent (the owner's ask to develop faster, their choice that "the 16 slowest run when their code changes, plus any full run that remains"): a unit
/// run skips a group of slow tests unless `PL_SLOW_TESTS` names it. `ios/Tools/slow_tests.py` names the groups whose code the
/// branch changes, and `tsan_unit_tests.sh`, the full run's unit run, asks for all of them.
enum SlowTests: String {
    case chart, tuner, imports, pages

    func skipUnlessAsked() throws {
        let asked = (ProcessInfo.processInfo.environment["PL_SLOW_TESTS"] ?? "").split(separator: ",")
        try XCTSkipUnless(
            asked.contains("all") || asked.contains(Substring(rawValue)),
            "slow test: set TEST_RUNNER_PL_SLOW_TESTS to \(rawValue) or all (ios/Tools/slow_tests.py)")
    }
}
