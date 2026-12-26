import XCTest

/// The library-looks journey of FirstRunUITests, in its own file to keep that file under the size limit; it shares the suite's server, sign-in and launch helpers.
extension FirstRunUITests {
    /// The look the account keeps for a library on the server, as "icon colour"; nil while it wears its original one.
    private func keptLook(_ library: String, _ me: Session) -> String? {
        let looks = api("GET", "me", token: me.token).1?["libraryLooks"] as? [[String: Any]]
        return looks?.first { $0["library"] as? String == library }.map { "\($0["icon"] ?? "") \($0["color"] ?? "")" }
    }

    private func waitUntilKept(_ look: String, for library: String, _ me: Session, file: StaticString = #filePath, line: UInt = #line) {
        let arrived = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.keptLook(library, me) == look }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [arrived], timeout: 40), .completed,
            "the account keeps \(keptLook(library, me) ?? "no look") for \(library), not \(look)", file: file, line: line)
    }

    /// From Settings: the sheet of one row of Icons and colors.
    private func openLook(of row: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let list = app.buttons["library-looks-row"]
        if !app.navigationBars["Icons and colors"].exists {
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 20), "Settings did not open", file: file, line: line)
            for _ in 0..<10 where !list.isHittable { app.swipeUp() }
            list.tap()
        }
        let library = app.buttons["look-of-\(row)"]
        XCTAssertTrue(library.waitForExistence(timeout: 10), "Icons and colors lists no \(row)", file: file, line: line)
        library.tap()
        XCTAssertTrue(app.buttons["look-save"].waitForExistence(timeout: 5), "\(row) did not open its sheet", file: file, line: line)
    }

    private func save(icon: String, color: String, in app: XCUIApplication) {
        app.buttons["look-color-\(color)"].tap()
        app.buttons["look-icon-\(icon)"].tap()
        app.buttons["look-save"].tap()
        XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 5), "Save closes the sheet, connected or not")
    }

    private func assertSheetShows(icon: String, color: String, _ message: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let shows = app.buttons["look-color-\(color)"].isSelected && app.buttons["look-icon-\(icon)"].isSelected
        XCTAssertTrue(shows, message, file: file, line: line)
        app.buttons["look-cancel"].tap()
        XCTAssertTrue(app.buttons["look-save"].waitForNonExistence(timeout: 5), file: file, line: line)
    }

    /// Intent (issue #1270, the owner's answer "With your account, on every device you sign in to", and the approved plan: a pick applies at
    /// once, waits while there is no connection and is sent later, and Delete my account clears it): one phone picks a look for Mine, then,
    /// opened with no server to reach, one for the Songbook; both reach the account, and a second install shows them after the sign-in.
    func testALibrarysLookGoesWithTheAccountAndWaitsForAConnection() {
        let id = "ui-looks-\(UUID().uuidString.prefix(8))"
        let me = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertFalse(me.token.isEmpty, "the server did not sign the test in")
        _ = makeChurch(for: me)
        defer { _ = api("DELETE", "me", token: signInThroughAPI(id, name: "Anna Visser").token) }

        var app = launch(id, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        openLook(of: "Mine", in: app)
        save(icon: "folder", color: "gray", in: app)
        shoot(app, "looks-1-first-phone")
        waitUntilKept("folder gray", for: "mine", me)
        app.terminate()

        // The same phone with nothing listening at its server's address.
        app = launch(LaunchScenario(route: "settings", arguments: ["-myPart", "Chords", "-smallestTextSize", "14"]))
        openLook(of: "Mine", in: app)
        assertSheetShows(icon: "folder", color: "gray", "the saved look is not on the phone without a connection", in: app)
        openLook(of: "Starter", in: app)
        save(icon: "star", color: "berry", in: app)
        openLook(of: "Starter", in: app)
        assertSheetShows(icon: "star", color: "berry", "a pick made without a connection does not show at once", in: app)
        shoot(app, "looks-2-no-connection")
        app.terminate()
        XCTAssertNil(keptLook("songbook", me), "the server got a pick made without a connection")

        app = launch(LaunchScenario(route: "settings", server: server, arguments: ["-myPart", "Chords", "-smallestTextSize", "14"]))
        waitUntilKept("star berry", for: "songbook", me)
        app.terminate()

        // Another device of the same person: a new install that signs in.
        app = launch(id, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        openLook(of: "Mine", in: app)
        assertSheetShows(icon: "folder", color: "gray", "Mine's look did not come with the account", in: app)
        openLook(of: "Starter", in: app)
        assertSheetShows(icon: "star", color: "berry", "the Songbook's look did not come with the account", in: app)
        shoot(app, "looks-3-second-install")
        app.navigationBars["Icons and colors"].buttons.firstMatch.tap()

        let delete = app.buttons["delete-account"]
        app.reveal(delete)
        delete.tap()
        app.buttons.matching(identifier: "delete-erase").firstMatch.tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 20), "deleting the account shows Welcome")
        app.openSettingsAsJustMe()
        openLook(of: "Mine", in: app)
        XCTAssertFalse(app.buttons["look-original"].exists, "Mine wears its original look again")
        shoot(app, "looks-4-after-deleting")
    }
}
