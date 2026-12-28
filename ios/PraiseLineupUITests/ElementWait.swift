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

    /// True once the element is out of a tap's reach, within `timeout` seconds: gone, or covered by the page that opened over it. While that
    /// page slides in, both pages exist and the one below still reads as hittable.
    func isCovered(within timeout: TimeInterval) -> Bool {
        holds(within: timeout) { !exists || !isHittable }
    }

    /// True once the element has kept one place for half a second, within `timeout` seconds. A page that turns with the phone lays its bar and
    /// its rows out at different moments, so a place read during the turn is not where a tap then lands.
    func standsStill(within timeout: TimeInterval) -> Bool {
        var last = CGRect.null
        var since = Date()
        return holds(within: timeout) {
            guard exists else { return false }
            let now = frame
            if now != last { (last, since) = (now, Date()) }
            return Date().timeIntervalSince(since) >= 0.5
        }
    }

    /// Answers a question iOS itself asks, such as for notifications, by tapping this button of it until the question has gone: true once
    /// it has, false when it still shows after `timeout` seconds. For about half a second while its question comes up iOS drops every touch.
    /// XCTest waits that out before a tap, except now and then on a simulator that has just started, and a test cannot read when it ends:
    /// from the first look the button stands still, enabled and hittable.
    func answersQuestion(within timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            tap()
            if holds(within: 2, { !exists }) { return true }
        } while Date() < deadline
        return false
    }
}

extension XCUIApplication {
    /// True once the on-screen keys are up and `field` has them, within `timeout` seconds. The keys come up before the field reports that
    /// it has them, and what is typed in between is dropped, so a test that types waits for both.
    func givesKeys(to field: XCUIElement, within timeout: TimeInterval) -> Bool {
        holds(within: timeout) { keyboards.firstMatch.exists && field.value(forKey: "hasKeyboardFocus") as? Bool == true }
    }

    /// True once the on-screen keys are up and `element` stands still above them, within `timeout` seconds. A sheet rises with the keys, both
    /// when a field in it is tapped and when the field takes them as the sheet opens, and a tap sent while it rises lands where the element
    /// was: a chord picked on the first look at its sheet was never taken.
    func standsAboveKeys(_ element: XCUIElement, within timeout: TimeInterval) -> Bool {
        let keys = otherElements.matching(identifier: "inputView").firstMatch
        let screen = frame
        var last = CGRect.null
        return holds(within: timeout) {
            guard keys.exists, element.exists else { return false }
            let (top, now) = (keys.frame.minY, element.frame)
            defer { last = now }
            return now == last && top < screen.maxY && now.maxY <= top + 0.5
        }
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

extension XCUIScreen {
    /// The screen once it stands still, as a PNG: an alert and a sheet exist before they have come up, so this is the first picture that is
    /// the same as the one before it, or the last one taken in five seconds.
    func stillPicture() -> Data {
        let deadline = Date().addingTimeInterval(5)
        var (last, picture) = (Data(), screenshot().pngRepresentation)
        while picture != last, Date() < deadline { (last, picture) = (picture, screenshot().pngRepresentation) }
        return picture
    }
}
