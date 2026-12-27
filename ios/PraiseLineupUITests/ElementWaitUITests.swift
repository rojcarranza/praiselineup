import XCTest

/// Intent (issue #1293, "UI tests look for an element at once, not after about a second"): the shared wait every UI test uses answers at
/// once for an element that is on the screen, and says one is missing only once its whole time limit has passed.
final class ElementWaitUITests: UITestCase {
    func testTheSharedWaitAnswersAtOnceAndGivesUpOnlyAtItsLimit() {
        let app = launch(LaunchScenario(route: "settings"))
        let title = app.navigationBars["Settings"]
        XCTAssertTrue(title.appears(within: 15), "Settings did not open")

        // The quickest of five: on a busy Mac a single look at the screen can itself take a second or two.
        let answers = (0..<5).map { _ in seconds { XCTAssertTrue(title.appears(within: 5)) } }
        XCTAssertLessThan(answers.min() ?? .infinity, 0.9, "an element on the screen was found late: \(answers)")

        let missing = seconds { XCTAssertFalse(app.buttons["no-such-button"].appears(within: 2)) }
        XCTAssertGreaterThanOrEqual(missing, 2, "a missing element was given up on before its time limit")
    }

    private func seconds(_ work: () -> Void) -> TimeInterval {
        let start = Date()
        work()
        return Date().timeIntervalSince(start)
    }
}
