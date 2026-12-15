// Moved from ios/README.md, where this suite was described (README line 99):
//
// a finger that rests on a row of a sheet and then scrolls its list, or drags the sheet taller, opening no role in
// the leader's assign sheet and picking no key in the Key sheet when it lifts, while a tap still does, at the largest
// text size (`SheetPressUITests`)

import XCTest

/// Intent (issue #969's goal): "a press that turns into a scroll of a sheet's list never triggers the row it started on, while a tap still
/// does". The finger rests on a row for 0.3 seconds, inside the tenth of a second to 0.8 seconds that opened the row before the fix, then
/// drags up and lifts. At the largest text size the leader's assign sheet holds more roles than it shows, so the drag scrolls its list; the
/// Key sheet opens at half height, so the drag first makes the sheet taller.
final class SheetPressUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-plRoute", route, "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        if !state.isEmpty { app.launchArguments += ["-plState", state] }
        app.launch()
        return app
    }

    /// Rests on `point` for 0.3 seconds, drags up by `distance` at a slow speed, holds still for 0.2 seconds and lifts.
    private func restThenDrag(_ app: XCUIApplication, from point: CGPoint, up distance: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
        start.press(forDuration: 0.3, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    func testARoleRestedOnAndScrolledAwayFromStaysClosedAndATapOpensIt() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(route: "schedule")
        let edit = app.buttons["Edit Sunday 1 November"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        edit.tap()
        XCTAssertTrue(app.buttons["Save and notify team"].waitForExistence(timeout: 5), "the assign sheet did not open")
        let list = app.scrollViews.containing(.any, identifier: "assign-Leader").firstMatch
        let area = list.frame
        let roles = list.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'assign-'")).allElementsBoundByIndex
        // The lowest role whose middle shows in the list's lower part, so the drag has room to scroll it.
        guard let role = roles.last(where: { $0.frame.midY > area.minY + area.height * 0.4 && $0.frame.midY < area.maxY - 40 }) else {
            return XCTFail("no role's middle shows in the lower part of the list: \(roles.map(\.frame)) in \(area)")
        }
        let before = role.frame
        restThenDrag(app, from: CGPoint(x: before.midX, y: before.midY), up: area.height * 0.4)
        XCTAssertLessThan(role.frame.minY, before.minY - 100, "the drag did not scroll the list")
        // An open role shows its people as chips, the last one Unassigned.
        let unassigned = app.buttons["Unassigned"]
        XCTAssertFalse(unassigned.waitForExistence(timeout: 2), "\(role.identifier) opened when the finger lifted after scrolling the list")
        role.tap()
        XCTAssertTrue(unassigned.waitForExistence(timeout: 2), "a tap on \(role.identifier) did not open it")
    }

    func testAKeyRestedOnAndDraggedAwayFromIsNotPickedAndATapPicksIt() throws {
        // On an iPad the Key sheet shows every key and stays the same height when dragged, so the drag neither scrolls nor moves anything.
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's Key sheet does not move or scroll under a drag")
        XCUIDevice.shared.orientation = .portrait
        let app = launch(route: "song-grace", state: "sheet=key")
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 10), "the Key sheet did not open")
        let bottom = app.frame.maxY
        // An unpicked key low in the sheet, so the drag has room to make the sheet taller.
        guard let key = keys(app).last(where: { !$0.isSelected && $0.frame.maxY < bottom - 60 }) else {
            return XCTFail("no unpicked key shows in the sheet: \(keys(app).map(\.label))")
        }
        let name = key.label
        let before = key.frame
        restThenDrag(app, from: CGPoint(x: before.midX, y: before.midY), up: 200)
        guard let moved = keys(app).first(where: { $0.label == name }) else { return XCTFail("\(name) left the sheet") }
        XCTAssertLessThan(moved.frame.minY, before.minY - 100, "the drag did not move the sheet")
        XCTAssertFalse(moved.isSelected, "\(name) was picked when the finger lifted after dragging the sheet")
        moved.tap()
        XCTAssertTrue(keys(app).first(where: { $0.label == name })?.isSelected == true, "a tap on \(name) did not pick it")
    }

    /// The Key sheet's key buttons that are not the song's own key (that one's name adds "chart key"): buttons named by a key alone, below
    /// the sheet's Close button and not covered by the sheet, since the chart behind the sheet names its chords too.
    private func keys(_ app: XCUIApplication) -> [XCUIElement] {
        let closeBottom = app.buttons["Close"].frame.maxY
        return app.buttons.matching(NSPredicate(format: "label MATCHES '^[A-G](b|#)?m?$'")).allElementsBoundByIndex
            .filter { $0.frame.minY > closeBottom && $0.isHittable }
    }
}
