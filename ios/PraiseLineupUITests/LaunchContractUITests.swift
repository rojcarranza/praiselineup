// the launch contract: what one launch changes is gone from the next (the display choices kept on the device)

import XCTest

/// Intent (PLS-1234's UI-launch part, "one test changes a display setting, the next reset launch must read the default"): a launch from an
/// empty store starts as a new install, so Dark, a light theme, a stage look and a text size picked in one test never reach the next
/// launch. Before the launch contract, `-plResetStore` forgot only what this person plays by hand-kept lists, and these choices stayed on
/// the simulator for whatever test ran next.
final class LaunchContractUITests: UITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testADisplayChoiceDoesNotReachTheNextLaunchFromAnEmptyStore() {
        let first = launch(LaunchScenario(route: "settings", freshRoot: true))
        first.chooseDisplayChoices()
        first.terminate()

        let next = launch(LaunchScenario(route: "settings", freshRoot: true))
        XCTAssertTrue(next.navigationBars["Settings"].waitForExistence(timeout: 15), "Settings did not open")
        next.assertNewInstallChoices("in a launch from an empty store after a test chose them")
    }

    /// Intent (the same part, "a relaunch in one test keeps its root"): a test that relaunches the app to check what it kept meets its own choices.
    func testARelaunchInTheSameTestKeepsWhatTheFirstLaunchChose() {
        let first = launch(LaunchScenario(route: "settings"))
        first.chooseDisplayChoices()
        first.terminate()

        let again = launch(LaunchScenario(route: "settings"))
        XCTAssertTrue(again.buttons["my-part-drums"].waitForExistence(timeout: 15), "Settings did not open")
        XCTAssertTrue(again.buttons["my-part-drums"].isSelected, "the relaunch lost My part")
    }

    /// Intent (issue #1297): the app a test drives is the one it launched, with its settings, also when the run is the first on a simulator an
    /// earlier run left a stage mode Live Activity on. `launch` ends the test when it is not; stage mode covers the page, so its launch is
    /// checked too.
    func testTheAppRunsWithThisTestsSettings() {
        let settings = launch(LaunchScenario(route: "settings"))
        XCTAssertTrue(settings.navigationBars["Settings"].waitForExistence(timeout: 15), "Settings did not open")
        settings.terminate()

        let stage = launch(LaunchScenario(route: "stage"))
        XCTAssertTrue(stage.buttons["Hold to exit"].waitForExistence(timeout: 15), "stage mode did not open")
    }

    /// Stage mode left without being closed, as a run that is stopped leaves it: the app's next launch and the next run meet what that left.
    func testAStoppedStageModeLeavesNothingBehind() {
        let stage = launch(LaunchScenario(route: "stage"))
        XCTAssertTrue(stage.buttons["Hold to exit"].waitForExistence(timeout: 15), "stage mode did not open")
        stage.terminate()
    }
}
