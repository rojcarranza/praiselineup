import XCTest

/// The library-looks journeys of FirstRunUITests, in their own file to keep that file under the size limit; they share the suite's server, sign-in and launch helpers.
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
            app.revealBelowTheBar(list, bar: app.navigationBars["Settings"], swipes: 12)
            list.tap()
        }
        // Mine, Songbook and Catalog are found by their id, a group by the name on its row.
        let library = app.buttons.matching(
            NSPredicate(format: "identifier == %@ OR (identifier BEGINSWITH 'look-of-' AND label BEGINSWITH %@)", "look-of-\(row)", row)
        ).firstMatch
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
        assertAGroupsFailedSaveSaysWhyInView(in: app)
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
        backToSettings(app)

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

    /// Intent (review of issue #1270's change): a group's look is not kept without a connection, so the sheet stays open and the reason
    /// stands above Save, in view without a scroll. On the iPad it was the last line of the scrolling part, below what shows.
    private func assertAGroupsFailedSaveSaysWhyInView(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        openLook(of: "New Life Church", in: app)
        app.buttons["look-color-berry"].tap()
        let save = app.buttons["look-save"]
        save.tap()
        let reason = app.staticTexts.matching(NSPredicate(format: "identifier == 'look-failure'")).firstMatch
        XCTAssertTrue(reason.waitForExistence(timeout: 30), "a group's save without a connection says nothing", file: file, line: line)
        app.waitUntilIdle()
        shoot(app, "looks-group-save-failed")
        XCTAssertFalse(reason.label.isEmpty, file: file, line: line)
        XCTAssertTrue(reason.isHittable, "something covers the reason", file: file, line: line)
        XCTAssertLessThanOrEqual(reason.frame.maxY, save.frame.minY, "the reason is not in view above Save", file: file, line: line)
        app.buttons["look-cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), file: file, line: line)
        openLook(of: "New Life Church", in: app)
        XCTAssertFalse(app.buttons["look-color-berry"].isSelected, "the group wears a look its server never got", file: file, line: line)
        app.buttons["look-cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), file: file, line: line)
    }

    private func backToSettings(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.navigationBars["Icons and colors"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Icons and colors leads back to Settings", file: file, line: line)
    }

    /// Intent (issue #1270, the approved plan: signed out a pick stays on the device until the sign-in, and goes to the account where it has
    /// no look of its own; Start over and Delete my account clear the looks, also when the songs stay): a Just me player picks a look, starts
    /// over, picks two more, signs in to an account that has a look for the Songbook, and deletes it but keeps their songs.
    func testALookPickedSignedOutIsClearedByStartOverAndGoesToTheAccountAtTheSignIn() {
        let id = "ui-looks-\(UUID().uuidString.prefix(8))"
        let me = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertFalse(me.token.isEmpty, "the server did not sign the test in")
        _ = api("PATCH", "me", token: me.token, body: ["ageConfirmed16": true])
        _ = api("PUT", "me/library-looks/songbook", token: me.token, body: ["icon": "star", "color": "teal"])
        XCTAssertEqual(keptLook("songbook", me), "star teal")

        let app = launch(id, name: "Anna Visser")
        app.openSettingsAsJustMe()
        openLook(of: "Mine", in: app)
        save(icon: "folder", color: "gray", in: app)
        openLook(of: "Mine", in: app)
        assertSheetShows(icon: "folder", color: "gray", "a pick made signed out does not show", in: app)
        backToSettings(app)
        let startOver = app.buttons["start-over"]
        app.reveal(startOver)
        startOver.tap()
        app.buttons.matching(identifier: "start-over-confirm").firstMatch.tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 20), "Start over shows Welcome")

        app.openSettingsAsJustMe()
        openLook(of: "Mine", in: app)
        XCTAssertFalse(app.buttons["look-original"].exists, "Start over left Mine its look")
        shoot(app, "looks-5-after-start-over")
        save(icon: "bookmark", color: "berry", in: app)
        openLook(of: "Starter", in: app)
        save(icon: "dove", color: "gold", in: app)
        XCTAssertNil(keptLook("mine", me), "a pick made signed out reached the account")
        backToSettings(app)
        let signIn = app.buttons["settings-sign-in"]
        app.revealBelowTheBar(signIn, bar: app.navigationBars["Settings"], swipes: 12)
        signIn.tap()
        app.chooseSignIn()
        waitUntilKept("bookmark berry", for: "mine", me)
        XCTAssertEqual(keptLook("songbook", me), "star teal", "the account's own look was replaced")
        openLook(of: "Starter", in: app)
        assertSheetShows(icon: "star", color: "teal", "the account's own look is not the one shown", in: app)
        shoot(app, "looks-6-signed-in")
        backToSettings(app)

        let delete = app.buttons["delete-account"]
        app.reveal(delete)
        delete.tap()
        app.buttons.matching(identifier: "delete-keep").firstMatch.tap()
        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Settings'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20), "a player who began alone is back on their own songs")
        settings.tap()
        openLook(of: "Mine", in: app)
        XCTAssertFalse(app.buttons["look-original"].exists, "the deleted account left Mine its look")
        shoot(app, "looks-7-after-deleting-with-songs-kept")
    }
}
