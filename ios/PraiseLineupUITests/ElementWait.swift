import XCTest

extension XCUIElement {
    /// The one way a UI test waits for an element to come up (`check_ui_waits.py` fails a `waitForExistence`): true as soon as the
    /// element exists, false when it has not come within `timeout` seconds.
    ///
    /// XCTest's `waitForExistence` looks first a whole second after it is called, also for an element that is already on the screen,
    /// which cost 67 of the 361 minutes of UI tests in the full run of 25 December 2026 (issue #1293). This looks at once, then every
    /// tenth of a second.
    ///
    /// It returns while the screen may still be moving, where the late first look left a second for that. So a test never leans on it for a
    /// pause: it waits for what it checks next, as with `waitForNonExistence` for an element that has to go, and
    /// `XCTAssertFalse(element.appears(within: 1))` for one that must not come up.
    func appears(within timeout: TimeInterval) -> Bool {
        holds(within: timeout) { exists }
    }
}

extension XCUIApplication {
    /// True once the on-screen keys are up and `field` has them, within `timeout` seconds. The keys come up before the field reports that
    /// it has them, and what is typed in between is dropped, so a test that types waits for both.
    func givesKeys(to field: XCUIElement, within timeout: TimeInterval) -> Bool {
        holds(within: timeout) { keyboards.firstMatch.exists && field.value(forKey: "hasKeyboardFocus") as? Bool == true }
    }
}

/// XCTest's own `XCTNSPredicateExpectation` also looks only once a second, so the shared waits do their own looking.
@MainActor private func holds(within timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    if condition() { return true }
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        if condition() { return true }
    }
    return false
}
