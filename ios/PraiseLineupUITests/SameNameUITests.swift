// Moved from ios/README.md, where this suite was described (README line 99):
//
// two members named Member each seeing only their own parts and posts as theirs on the schedule, Members and the feed
// menu, and blocking one leaving the other shown (`SameNameUITests`)

import XCTest

/// Intent (PLS-587): "Rosters, blocking and the feed tell apart two members of one group who share a display name, such as two people the
/// server named 'Member'." `-plState groups=2,repro=same-name` seeds this person and a second member of New Life Church, both named Member:
/// the other plays keys on the coming Sunday and this person drums, and each has a post on the feed. No server stands behind them.
/// With PL_SHOTS_DIR set the journey also photographs each step, for the pictures that go with the change.
final class SameNameUITests: UITestCase {
    private let theirPost = "post-0DDD0001-4019-42AF-B2B2-5CA463ED2D9A"
    private let myPost = "post-0DDD0002-4019-42AF-B2B2-5CA463ED2D9A"

    /// Opens New Life Church's own page from the list of groups, on its feed.
    private func openNewLife() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "team", "-plResetStore", "-plState", "groups=2,repro=same-name", "-smallestTextSize", "14", "-myPart", "Drums",
                               "-appearance", "Light"]
        app.launch()
        let church = app.buttons["group-C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A"]
        XCTAssertTrue(church.waitForExistence(timeout: 8))
        church.tap()
        XCTAssertTrue(app.staticTexts["See you Sunday"].waitForExistence(timeout: 5), "the feed holds the other Member's post")
        return app
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    /// The post's More button, which opens what this person may do with it.
    private func menu(of post: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == 'More'", post)).firstMatch
    }

    /// Closes a post's menu, a popover, by a tap outside it, as a finger would.
    private func closeMenu(in app: XCUIApplication, showing button: String) {
        app.otherElements.matching(identifier: "PopoverDismissRegion").allElementsBoundByIndex.first(where: \.isHittable)?.tap()
        XCTAssertTrue(app.buttons[button].waitForNonExistence(timeout: 3), "the menu closed")
    }

    private func members(in app: XCUIApplication) {
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["3 members"].waitForExistence(timeout: 3))
    }

    func testOnlyMyOwnPostAndPartsAreMineAndMembersReadsYouOnce() {
        let app = openNewLife()
        shoot("feed")

        let theirs = menu(of: theirPost, in: app)
        XCTAssertTrue(theirs.waitForExistence(timeout: 3))
        theirs.tap()
        XCTAssertTrue(app.buttons["Block Member"].waitForExistence(timeout: 3), "the other Member's post offers Block")
        XCTAssertTrue(app.buttons["Report post"].exists)
        XCTAssertFalse(app.buttons["Delete my post"].exists, "and is not mine to delete")
        shoot("feed-their-menu")
        closeMenu(in: app, showing: "Block Member")

        let mine = menu(of: myPost, in: app)
        XCTAssertTrue(mine.waitForExistence(timeout: 3))
        mine.tap()
        XCTAssertTrue(app.buttons["Delete my post"].waitForExistence(timeout: 3), "my own post is mine to delete")
        XCTAssertFalse(app.buttons["Block Member"].exists, "and offers no block of myself")
        closeMenu(in: app, showing: "Delete my post")

        app.buttons["Schedule"].tap()
        let parts = app.descendants(matching: .any)
        XCTAssertTrue(parts.matching(NSPredicate(format: "label == 'Drums, you'")).firstMatch.waitForExistence(timeout: 3), "drums are mine")
        XCTAssertTrue(parts.matching(NSPredicate(format: "label == 'Keys, Member'")).firstMatch.exists, "keys are the other Member's")
        XCTAssertFalse(parts.matching(NSPredicate(format: "label == 'Keys, you'")).firstMatch.exists)
        shoot("schedule")

        members(in: app)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Member · You'")).count, 1, "of the two Members, one is me")
        shoot("members")
    }

    func testBlockingTheOtherMemberHidesOnlyTheirPost() {
        let app = openNewLife()
        menu(of: theirPost, in: app).tap()
        XCTAssertTrue(app.buttons["Block Member"].waitForExistence(timeout: 3))
        app.buttons["Block Member"].tap()
        XCTAssertTrue(app.alerts["Block Member?"].waitForExistence(timeout: 3))
        app.alerts["Block Member?"].buttons["Block"].tap()

        XCTAssertTrue(app.staticTexts["See you Sunday"].waitForNonExistence(timeout: 3), "the other Member's post leaves the feed")
        XCTAssertTrue(app.staticTexts["Thank you all for tonight"].exists, "my own post stays")
        shoot("feed-blocked")

        members(in: app)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Unblock'")).count, 1, "only the other Member reads as blocked")
        XCTAssertTrue(app.staticTexts["Member · You"].exists, "and I am still on the list as myself")
        shoot("members-blocked")
    }
}
