import XCTest

/// Unsaved work on a song when the server ends the sign-in, against the local server as the rest of `FirstRunUITests`.
///
/// Intent: "A leader's change in Edit chart to a group's song, saved after the server ended their sign-in, is in the song and sent after the
/// same person signs in again, or the app asks about it." The page goes with its group, and an alert the page had put up stayed over
/// Welcome with a Save that did nothing. Every other page goes too, so the person's own songs are asked about as well.
extension FirstRunUITests {
    func testTheQuestionThatIsUpWhenTheServerEndsTheSignInStillSavesTheChart() throws {
        let (app, leader, church) = try openLeadersSong()
        changeAChordForEveryone(app)
        app.buttons["edit-done"].tap()
        XCTAssertTrue(question(app).buttons["Keep editing"].appears(within: 5), "Done asks about the change")
        shoot(app, "ended-asked-on-the-page")

        try endTheAppsSignIn(app)
        XCTAssertTrue(question(app).buttons["Keep editing"].waitForNonExistence(timeout: 40), "there is no page to go on editing")
        saveOverWelcomeAndSignInAgain(app, shot: "ended-chart")
        XCTAssertFalse(app.staticTexts["chord G"].firstMatch.exists, "the song has the change")
        XCTAssertFalse(chart(of: church, leader).contains("[G]"), "and so has the server")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    func testTypedTextIsAskedAboutWhenTheServerEndsTheSignIn() throws {
        let (app, leader, church) = try openLeadersSong()
        typeInTheText("Zz", app)

        try endTheAppsSignIn(app)
        saveOverWelcomeAndSignInAgain(app, shot: "ended-text")
        XCTAssertTrue(chart(of: church, leader).contains("Zz"), "the server has the typed words")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    /// Someone who began as Just me sees no Welcome: every page closes under the question, in both tabs that had one open, and their own song
    /// is there with what they typed. A tab whose pages iOS had not closed stayed on a blank page for good.
    func testSomeoneWhoBeganAsJustMeIsAskedAboutTheirOwnSongAndFindsTheirTabsAgain() throws {
        let id = "ui-own-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertEqual(api("PATCH", "me", token: person.token, body: ["ageConfirmed16": true]).0, 200)
        let app = launch(
            LaunchScenario(
                route: "settings", state: "justMe=1,own=1,ownSetlist=1", server: server,
                arguments: ["-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", id, "-plTestName", "Anna Visser"], freshRoot: true))
        let signIn = app.buttons["settings-sign-in"]
        XCTAssertTrue(signIn.appears(within: 20), "Settings offers Sign in")
        signIn.tap()
        app.chooseSignIn()
        XCTAssertTrue(signIn.waitForNonExistence(timeout: 20) && app.waitUntilIdle(), "signed in; no sync round runs without a group")
        open("My song 1", app)
        app.section("Home").tap()
        if UIDevice.current.userInterfaceIdiom != .pad { app.navigationBars["Settings"].buttons["BackButton"].tap() }
        let practice = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'")).firstMatch
        XCTAssertTrue(practice.appears(within: 10), "Practice has the song")
        practice.tap()
        typeInTheText("Zz", app)

        try endTheAppsSignIn(app)
        let save = question(app).buttons["Save"]
        XCTAssertTrue(save.appears(within: 40), "the app asks about the person's own song")
        shoot(app, "ended-own-asked-over-practice")
        save.tap()
        XCTAssertTrue(practice.appears(within: 10) && practice.isHittable, "Home is back on Practice")
        shoot(app, "ended-own-practice")
        open("My song 1", app)
        app.openTextEditor()
        XCTAssertTrue((app.textViews["chart-editor"].value as? String ?? "").contains("Zz"), "the song has the typed words")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    // MARK: Steps

    private func question(_ app: XCUIApplication) -> XCUIElement { app.alerts["Save your changes?"] }

    /// A leader's song on the server, open on the phone they signed in on.
    private func openLeadersSong() throws -> (XCUIApplication, leader: Session, church: String) {
        let id = "ui-lead-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(id, name: "Anna Visser")
        let church = makeChurch(for: leader).id
        let made = api(
            "POST", "churches/\(church)/songs", token: leader.token,
            body: [
                "title": "Evening Song", "artist": "Anna", "writers": "Anna", "copyright": "Public domain", "source": "public_domain",
                "chordpro": "{title: Evening Song}\n{key: D}\n\n[D]Evening [G]falls on us", "key": "D", "tempo": 72, "timeSignature": "4/4",
                "stageNote": "", "feel": "", "countIn": true,
            ])
        XCTAssertTrue((200...201).contains(made.0), "the song is on the server: \(made)")
        let app = launch(id, name: "Anna Visser")
        signIn(app)
        open("Evening Song", app)
        return (app, leader, church)
    }

    private func signIn(_ app: XCUIApplication) {
        app.buttons["I already have an account"].tap()
        app.chooseSignIn()
        // `section` brings out an upright iPad's tucked sidebar only if the page beside it shows when it is called (issue #1052).
        XCTAssertTrue(app.navigationBars["This Sunday"].appears(within: 30) && app.waitUntilIdle(), "signed in, on the group's first page")
    }

    private func open(_ title: String, _ app: XCUIApplication) {
        app.section("Library").tap()
        let song = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(song.appears(within: 30), "\(title) is in the Library's list")
        song.tap()
        XCTAssertTrue(app.buttons["song-edit"].appears(within: 20), "\(title) is open")
    }

    private func typeInTheText(_ words: String, _ app: XCUIApplication) {
        app.openTextEditor()
        let editor = app.textViews["chart-editor"]
        XCTAssertTrue(editor.appears(within: 10), "the song editor is open")
        editor.tap()
        editor.typeText(words)
    }

    private func changeAChordForEveryone(_ app: XCUIApplication) {
        app.buttons["song-edit"].tap()
        let everyone = app.buttons["For everyone"]
        XCTAssertTrue(everyone.appears(within: 5), "a leader may change the team's chart")
        everyone.tap()
        app.staticTexts["chord G"].firstMatch.tap()
        let remove = app.buttons["Remove chord"]
        XCTAssertTrue(remove.appears(within: 5), "the team's chord menu is open")
        remove.tap()
        XCTAssertEqual(app.staticTexts["edit-status"].label, "1 change for everyone")
    }

    /// Ends the app's own session on the server, with the token the launch keeps in its data root (`FileSessionStorage`). The app asks the
    /// server again as it comes back to the front.
    private func endTheAppsSignIn(_ app: XCUIApplication) throws {
        let device = try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"], "a simulator")
        let apps = URL(fileURLWithPath: device).appendingPathComponent("Containers/Data/Application")
        let tokens = try FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil).compactMap {
            try? String(
                contentsOf: $0.appendingPathComponent("Library/Application Support/PraiseLineupTestRoots/\(dataRoot)/session-token"), encoding: .utf8)
        }
        XCTAssertEqual(tokens.count, 1, "the app keeps its session in this test's data root")
        XCTAssertEqual(api("DELETE", "me/session", token: tokens.first).0, 204, "the server ends the session")
        XCUIDevice.shared.press(.home)
        app.activate()
    }

    private func saveOverWelcomeAndSignInAgain(_ app: XCUIApplication, shot: String) {
        XCTAssertTrue(app.buttons["I already have an account"].appears(within: 40), "the app goes back to Welcome")
        let save = question(app).buttons["Save"]
        XCTAssertTrue(save.appears(within: 10), "and asks about the change")
        shoot(app, "\(shot)-asked-over-welcome")
        save.tap()
        XCTAssertTrue(question(app).waitForNonExistence(timeout: 5), "the question is answered")
        signIn(app)
        open("Evening Song", app)
        XCTAssertTrue(app.waitUntilIdle(), "nothing waits to be sent")
        shoot(app, "\(shot)-signed-in-again")
    }

    private func chart(of church: String, _ leader: Session) -> String {
        apiRows("churches/\(church)/songs", token: leader.token).first { $0["title"] as? String == "Evening Song" }?["chordpro"] as? String ?? ""
    }
}
