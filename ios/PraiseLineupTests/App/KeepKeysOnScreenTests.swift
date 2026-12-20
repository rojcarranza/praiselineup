import XCTest

@testable import PraiseLineup

/// Intent (issue #728's goal): a UI test that types keeps its usual pace afterwards. `KeepKeysOnScreen` keeps the simulator's keys up while
/// the harness types by replacing a private UIKit method on two classes. A UIKit that renames either would quietly bring back the
/// 60-second waits after typing, which only the nightly run's length shows.
final class KeepKeysOnScreenTests: XCTestCase {
    #if DEBUG && targetEnvironment(simulator)
        func testTheKeyboardStopsMinimizingTheKeysOnItsOwn() {
            XCTAssertTrue(
                KeepKeysOnScreen.apply(), "this simulator's UIKit lacks a method KeepKeysOnScreen replaces, so the harness's typing minimizes the keys again")
        }
    #endif
}
