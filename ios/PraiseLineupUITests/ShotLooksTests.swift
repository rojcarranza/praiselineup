import XCTest

/// Intent (the ask that split the picture check by look): "make each of the four looks its own test" in the four screenshot
/// harnesses, so a run can share looks between simulators, and "every state is still compared in every look". These tests need no app.
final class ShotLooksTests: UITestCase {
    private let lookTests = ["testDarkDefault", "testDarkLargest", "testLightDefault", "testLightLargest"]

    func testEveryHarnessHasOneTestForEachLook() {
        let harnesses: [UITestCase.Type] = [
            ChartStateScreenshots.self, SundayStageScreenshots.self, TeamToolsScreenshots.self, EditorScreenshots.self,
        ]
        for harness in harnesses {
            // A suite names each test "-[Harness testName]".
            let names = harness.defaultTestSuite.tests.map { String($0.name.split(separator: " ").last!.dropLast()) }
            // Stage mode's demo driver shares the Sunday harness and photographs nothing.
            XCTAssertEqual(names.filter { $0 != "testDriveStageModeForTheDemo" }.sorted(), lookTests, "\(harness)")
        }
    }

    func testTheFourTestsCompareEachSteadyStateOnceInEveryLook() {
        for mode in [ShotRun.Mode.check, .record] {
            for dark in [false, true] {
                for steady in [false, true] {
                    let taken = ShotVariant.allCases.flatMap { look in
                        ShotRun(mode: mode, look: look, folder: nil, only: []).variants(dark: dark, steady: steady)
                    }
                    let wanted: [ShotVariant] = steady && !dark ? [.lightDefault, .darkDefault, .lightLargest, .darkLargest] : []
                    XCTAssertEqual(taken, wanted, "\(mode), dark \(dark), steady \(steady)")
                }
            }
        }
    }
}
