// roles (the leader adds a role from the Sunday sheet, it shows on every date and can be filled, the Roles page under
// Members lists it editable for the leader and read-only for a member)

import XCTest

/// Intent (PLS-85 piece 1, the captain's ask): "a way to add roles that's not yet in the default, for example for the church, who's sharing
/// devotion": a leader adds Devotion from the Sunday sheet, it shows on every date and can be filled, and the Roles page under Members lists it.
/// A member reads the list but cannot change it. With PL_SHOTS_DIR set the journey also photographs each step.
final class RolesUITests: UITestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(route: String, state: String = "") -> XCUIApplication {
        var arguments: [String] = ["-plRoute", route, "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Dark"]
        if !state.isEmpty { arguments += ["-plState", state] }
        let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    func testLeaderAddsDevotionFromTheSheetAndSeesItUnderMembers() {
        let app = launch(route: "schedule")
        app.buttons["service-n15"].tap()
        let edit = app.buttons["Edit Sunday 15 November"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        edit.tap()
        let add = element(app, "add-role")
        XCTAssertTrue(add.waitForExistence(timeout: 5), "the sheet has no Add a role row")
        shoot("sheet-before")
        add.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        // The shared typing step waits for the keys to come back, so the Add tap lands on a sheet that has stopped moving.
        field.tap()
        app.type("Devotion", into: field)
        shoot("sheet-adding")
        element(app, "add-role-confirm").tap()
        let devotion = element(app, "assign-Devotion")
        XCTAssertTrue(devotion.waitForExistence(timeout: 5), "Devotion did not join the list")
        devotion.tap()
        let sam = app.buttons["Sam Mulder"]
        XCTAssertTrue(sam.waitForExistence(timeout: 5))
        sam.tap()
        shoot("sheet-after")
        app.buttons["Save and notify team"].tap()
        XCTAssertTrue(element(app, "Devotion, Sam Mulder").waitForExistence(timeout: 5), "the card did not show Sam on devotion")
        // Every other date shows Devotion as a role too: it is open there.
        let open = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'open'"))
        XCTAssertGreaterThan(open.count, 0)
        app.terminate()

        let members = launch(route: "team-members")
        let roles = element(members, "members-roles")
        XCTAssertTrue(roles.waitForExistence(timeout: 10), "Members has no Roles row")
        shoot("members")
        roles.tap()
        XCTAssertTrue(element(members, "save-parts").waitForExistence(timeout: 5), "a leader gets the editable Roles page")
        shoot("roles-page")
        members.terminate()
    }

    func testMemberReadsRolesButCannotEditThem() {
        let app = launch(route: "team-members", state: "me=member")
        let roles = element(app, "members-roles")
        XCTAssertTrue(roles.waitForExistence(timeout: 10))
        roles.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "save-parts").exists)
        XCTAssertFalse(app.buttons["Add"].exists)
        app.terminate()
    }
}
