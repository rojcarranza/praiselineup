import XCTest

/// Unsaved work on a song when the server ends the sign-in, and the requests it refuses for that (an account deletion, a linked sign-in, a
/// name, a leave and a new group), against the local server as the rest of `FirstRunUITests`.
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
        looksLight()
        let (app, leader, church) = try openLeadersSong()
        typeInTheText("Zz", app)

        try endTheAppsSignIn(app)
        XCTAssertTrue(app.buttons["I already have an account"].appears(within: 40), "the app goes back to Welcome")
        XCTAssertTrue(question(app).appears(within: 40), "the app asks about the change")
        try expectButtonsRead(["Save"], on: question(app), in: app)
        // iOS's own red, which an app cannot change, reads at 3.4:1 in the dark look and at 2.8:1 on a light page. 3:1 is what WCAG asks of a control.
        try expectButtonsRead(["Discard changes"], at: 3, on: question(app), in: app)
        saveOverWelcomeAndSignInAgain(app, shot: "ended-text")
        XCTAssertTrue(chart(of: church, leader).contains("Zz"), "the server has the typed words")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    /// Someone who began as Just me sees no Welcome: every page closes under the question, in both tabs that had one open, and their own song
    /// is there with what they typed. A tab whose pages iOS had not closed stayed on a blank page for good.
    func testSomeoneWhoBeganAsJustMeIsAskedAboutTheirOwnSongAndFindsTheirTabsAgain() throws {
        let (app, person) = signedInAfterJustMe(songs: "own=1,ownSetlist=1")
        open("My song 1", app)
        app.section("Home").tap()
        if UIDevice.current.userInterfaceIdiom != .pad { app.navigationBars["Settings"].buttons["BackButton"].tap() }
        let practice = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'")).firstMatch
        XCTAssertTrue(practice.appears(within: 10), "Practice has the song")
        practice.tap()
        typeInTheText("Zz", app)

        try endTheAppsSignIn(app)
        saveInTheQuestion(app, shot: "ended-own-asked-over-practice")
        XCTAssertTrue(practice.appears(within: 10) && practice.isHittable, "Home is back on Practice")
        shoot(app, "ended-own-practice")
        open("My song 1", app)
        app.openTextEditor()
        XCTAssertTrue((app.textViews["chart-editor"].value as? String ?? "").contains("Zz"), "the song has the typed words")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    /// Another device deletes the group's song first, so the typed words have no song left to go to: the question says that Save makes a new
    /// one, which is in the group after the next sign-in.
    func testTypedTextForAGroupSongDeletedElsewhereIsKeptWhenTheServerEndsTheSignIn() throws {
        let (app, leader, church) = try openLeadersSong()
        typeInTheText("Zz", app)
        let old = try XCTUnwrap(songs(of: church, leader).first?["id"] as? String, "the song is on the server")
        XCTAssertEqual(api("DELETE", "churches/\(church)/songs/\(old)", token: leader.token).0, 204, "another device deletes it")
        hearsOfTheDelete("Evening Song", app)

        try endTheAppsSignIn(app)
        let words = saveOverWelcome(app, shot: "ended-deleted-text")
        signIn(app)
        app.section("Library").tap()
        XCTAssertTrue(app.waitUntilIdle(), "nothing waits to be sent")
        shoot(app, "ended-deleted-text-library")
        openFromTheList("Evening Song", app)
        let kept = songs(of: church, leader).filter { $0["id"] as? String != old }.compactMap { $0["chordpro"] as? String }
        XCTAssertEqual(kept.map { $0.contains("Zz") }, [true], "the server has the typed words in one new song")
        XCTAssertTrue(words.contains(makesANewSong), "the question said so: \(words)")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    /// The same for a song of the person's own, which their other device deleted: the new one is in their Library at once.
    func testTypedTextForAnOwnSongDeletedElsewhereIsKeptWhenTheServerEndsTheSignIn() throws {
        let (app, person) = signedInAfterJustMe(songs: "own=1")
        open("My song 1", app)
        typeInTheText("Zz", app)
        deleteOwnSong("own-1", person)
        hearsOfTheDelete("My song 1", app)

        try endTheAppsSignIn(app)
        let words = saveInTheQuestion(app, shot: "ended-deleted-own-asked")
        app.section("Library").tap()
        XCTAssertTrue(app.waitUntilIdle())
        shoot(app, "ended-deleted-own-library")
        openFromTheList("My song 1", app)
        app.openTextEditor()
        XCTAssertTrue((app.textViews["chart-editor"].value as? String ?? "").contains("Zz"), "the new song has the typed words")
        XCTAssertTrue(words.contains(makesANewSong), "the question said so: \(words)")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    /// Intent: "When Delete my account fails because the server has already ended the sign-in, the person is told on iPhone and iPad that the
    /// account was not deleted." The refusal also signs them out, and Settings went with the alert it held.
    func testADeletionTheServerRefusesAsTheSignInEndedSaysTheAccountIsStillThere() throws {
        let (app, person) = signedInAfterJustMe(songs: "own=1,ownSetlist=1")
        let delete = app.buttons["delete-account"]
        app.reveal(delete)
        delete.tap()
        let confirm = app.buttons.matching(identifier: "delete-erase").firstMatch
        XCTAssertTrue(confirm.appears(within: 5), "Delete my account asks what stays")
        try endTheAppsSession()
        confirm.tap()
        let refusal = app.alerts["Could not delete your account"]
        XCTAssertTrue(refusal.appears(within: 20), "the app says that the account was not deleted")
        XCTAssertTrue(refusal.staticTexts["Your sign-in has ended. Sign in again."].exists, "and why: \(refusal.debugDescription)")
        shoot(app, "ended-delete-refused")
        refusal.buttons["OK"].tap()
        XCTAssertTrue(refusal.waitForNonExistence(timeout: 5), "the alert closes")
        let practice = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'")).firstMatch
        XCTAssertTrue(practice.appears(within: 10) && practice.isHittable, "Home is back on Practice, with nothing erased")
        shoot(app, "ended-delete-refused-after")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204, "the account was still on the server")
    }

    /// The same on first run, whose Delete this account asks from a page that the refusal replaces with Welcome.
    func testADeletionRefusedOnFirstRunAsTheSignInEndedSaysTheAccountIsStillThere() throws {
        looksLight()
        let id = "ui-stuck-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Gerrit Stuck")
        let app = launch(id, name: "Gerrit Stuck", extra: ["-appearance", "Light"])
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        let delete = app.buttons["first-run-delete"]
        XCTAssertTrue(delete.appears(within: 20), "a sign-in with no group stays on first run")
        delete.tap()
        let confirm = app.buttons.matching(identifier: "delete-erase").firstMatch
        XCTAssertTrue(confirm.appears(within: 5), "Delete this account asks what stays")
        try endTheAppsSession()
        confirm.tap()
        let refusal = app.alerts["Could not delete your account"]
        XCTAssertTrue(refusal.appears(within: 20), "the app says that the account was not deleted")
        shoot(app, "ended-delete-refused-first-run")
        try expectButtonsRead(["OK"], on: refusal, in: app)
        refusal.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["welcome-sign-in"].appears(within: 10), "Welcome offers the sign-in again")
        app.buttons["welcome-sign-in"].tap()
        let apple = app.buttons["sign-in-apple"]
        XCTAssertTrue(apple.appears(within: 5), "the sign-in sheet opens")
        shoot(app, "ended-delete-refused-first-run-sheet")
        let fill = try ScreenColors(XCUIScreen.main.screenshot(), of: app)
            .color(at: CGPoint(x: apple.frame.minX + apple.frame.width / 8, y: apple.frame.midY))
        XCTAssertLessThan(fill.max() ?? 255, 30, "the sheet has the Light look again: its Sign in with Apple is black, not \(fill)")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204, "the account was still on the server")
    }

    /// Intent: "On the Settings page, linking a sign-in that is refused because the sign-in has ended shows a message instead of nothing." The
    /// refusal also signs the person out, and Settings went with the alert it held.
    func testALinkTheServerRefusesAsTheSignInEndedSaysSo() throws {
        let (app, person) = signedInAfterJustMe(songs: "own=1,ownSetlist=1")
        let link = app.buttons["link-google"]
        app.reveal(link)
        try endTheAppsSession()
        link.tap()
        let refusal = app.alerts["Could not link the sign-in"]
        let told = refusal.appears(within: 20)
        shoot(app, "ended-link-refused")
        XCTAssertTrue(told, "the app says that the sign-in was not linked")
        XCTAssertTrue(refusal.staticTexts["Your sign-in has ended. Sign in again."].exists, "and why: \(refusal.debugDescription)")
        refusal.buttons["OK"].tap()
        XCTAssertTrue(refusal.waitForNonExistence(timeout: 5), "the alert closes")
        let practice = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'")).firstMatch
        XCTAssertTrue(practice.appears(within: 10) && practice.isHittable, "Home is back on Practice")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    /// The same for someone who began by signing in, whose Settings gives way to Welcome.
    func testALinkRefusedAsTheSignInEndedReadsOverWelcome() throws {
        looksLight()
        let id = "ui-link-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(id, name: "Anna Visser")
        _ = makeChurch(for: leader)
        let app = launch(id, name: "Anna Visser", extra: ["-plRoute", "settings", "-appearance", "Light"])
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.buttons["rename-group"].appears(within: 20), "signed in, Settings shows the leader's church")
        let link = app.buttons["link-google"]
        app.reveal(link)
        try endTheAppsSession()
        link.tap()
        let refusal = app.alerts["Could not link the sign-in"]
        XCTAssertTrue(refusal.appears(within: 20), "the app says that the sign-in was not linked")
        shoot(app, "ended-link-refused-over-welcome")
        try expectButtonsRead(["OK"], on: refusal, in: app)
        refusal.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["welcome-sign-in"].appears(within: 10), "Welcome offers the sign-in again")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    /// Intent: "On Profile, a request refused because the sign-in has ended shows that refusal instead of nothing." Profile goes with the
    /// sign-in, and the line under the name field with it.
    func testANameRefusedAsTheSignInEndedSaysSo() throws {
        let (app, person) = signedInAfterJustMe(songs: "own=1,ownSetlist=1")
        app.buttons["settings-profile"].tap()
        let name = app.textFields["profile-name"]
        XCTAssertTrue(name.appears(within: 10), "Profile is open")
        name.tap()
        name.typeText(" Jr")
        try endTheAppsSession()
        app.buttons["save-profile-name"].tap()
        read("Could not save your name", app, shot: "ended-name-refused")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    /// The same for the Leave sheet, which the Members page puts up and which goes with that page.
    func testALeaveRefusedAsTheSignInEndedSaysSo() throws {
        let leader = signInThroughAPI("ui-lead-\(UUID().uuidString.prefix(8))", name: "Anna Visser")
        let church = makeChurch(for: leader, named: "Praise Church")
        let id = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(id, name: "Daniel Bakker")
        XCTAssertEqual(api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true]).0, 200)
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200)
        let app = launch(id, name: "Daniel Bakker")
        signIn(app)
        app.section("Groups").tap()
        app.buttons["Members"].tap()
        let leave = app.buttons["Leave Praise Church"]
        app.reveal(leave)
        leave.tap()
        let confirm = app.buttons["leave-confirm"]
        XCTAssertTrue(confirm.appears(within: 5), "Leave asks first")
        try endTheAppsSession()
        confirm.tap()
        let refusal = app.alerts["Could not leave the group"]
        XCTAssertTrue(refusal.appears(within: 20), "the app says that the group was not left")
        shoot(app, "ended-leave-refused")
        refusal.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["welcome-sign-in"].appears(within: 10), "Welcome offers the sign-in again")
        XCTAssertEqual(api("DELETE", "me", token: member.token).0, 204)
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }

    /// The same on first run, where the refusal replaces the Create form with Welcome.
    func testACreateRefusedAsTheSignInEndedSaysSo() throws {
        looksLight()
        let id = "ui-stuck-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Gerrit Stuck")
        let app = launch(id, name: "Gerrit Stuck", extra: ["-appearance", "Light"])
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.buttons["choice-band"].appears(within: 20), "a sign-in with no group stays on first run")
        app.buttons["choice-band"].tap()
        let name = app.textFields["band-name"]
        XCTAssertTrue(name.appears(within: 10))
        name.tap()
        name.typeText("The Wanderers")
        app.staticTexts["Start your band"].tap()
        app.buttons["I am 16 or older"].tap()
        try endTheAppsSession()
        app.buttons["Start band"].tap()
        let refusal = app.alerts["Could not create the group"]
        XCTAssertTrue(refusal.appears(within: 20), "the app says that the band was not made")
        shoot(app, "ended-create-refused")
        try expectButtonsRead(["OK"], on: refusal, in: app)
        refusal.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["welcome-sign-in"].appears(within: 10), "Welcome offers the sign-in again")
        XCTAssertEqual(api("DELETE", "me", token: person.token).0, 204)
    }

    private var makesANewSong: String { "The song you opened is no longer in the library. Saving makes a new song." }

    // MARK: Steps

    /// Puts the device in light appearance for this test, which is what the app follows with Appearance on Automatic.
    private func looksLight() {
        let device = XCUIDevice.shared
        let before = device.appearance
        addTeardownBlock { device.appearance = before }
        device.appearance = .light
    }

    /// Intent: "In the Light look, the buttons of every iOS message over the dark Welcome page are readable." Readable is 4.5:1, which WCAG asks
    /// of body text. Looks again for up to three seconds, since a message fades in.
    private func expectButtonsRead(_ names: [String], at least: Double = 4.5, on message: XCUIElement, in app: XCUIApplication) throws {
        for name in names {
            let frame = message.buttons[name].frame
            let deadline = Date().addingTimeInterval(3)
            var ratio = 0.0
            repeat { ratio = try ScreenColors(XCUIScreen.main.screenshot(), of: app).wordContrast(in: frame) } while ratio < least && Date() < deadline
            print("contrast of \(name): \(ratio)")
            XCTAssertGreaterThanOrEqual(ratio, least, "\(name) reads at \(String(format: "%.2f", ratio)):1 on its button")
        }
    }

    /// Reads the refusal, closes it, and finds Home again.
    private func read(_ title: String, _ app: XCUIApplication, shot: String) {
        let refusal = app.alerts[title]
        let told = refusal.appears(within: 20)
        shoot(app, shot)
        XCTAssertTrue(told, "the app says \(title)")
        XCTAssertTrue(refusal.staticTexts["Your sign-in has ended. Sign in again."].exists, "and why: \(refusal.debugDescription)")
        refusal.buttons["OK"].tap()
        XCTAssertTrue(refusal.waitForNonExistence(timeout: 5), "the alert closes")
        let practice = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todays-practice-song-'")).firstMatch
        XCTAssertTrue(practice.appears(within: 10) && practice.isHittable, "Home is back on Practice")
    }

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

    /// Someone who began as Just me with songs of their own, signed in from Settings and in no group.
    private func signedInAfterJustMe(songs: String) -> (XCUIApplication, Session) {
        let id = "ui-own-\(UUID().uuidString.prefix(8))"
        let person = signInThroughAPI(id, name: "Anna Visser")
        XCTAssertEqual(api("PATCH", "me", token: person.token, body: ["ageConfirmed16": true]).0, 200)
        let app = launch(
            LaunchScenario(
                route: "settings", state: "justMe=1,\(songs)", server: server,
                arguments: ["-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", id, "-plTestName", "Anna Visser"], freshRoot: true))
        let signIn = app.buttons["settings-sign-in"]
        XCTAssertTrue(signIn.appears(within: 20), "Settings offers Sign in")
        signIn.tap()
        app.chooseSignIn()
        XCTAssertTrue(signIn.waitForNonExistence(timeout: 20) && app.waitUntilIdle(), "signed in; no sync round runs without a group")
        return (app, person)
    }

    /// The person's other device deletes their song a minute from now, so later than its last change here.
    private func deleteOwnSong(_ id: String, _ person: Session) {
        var request = URLRequest(url: URL(string: "plus/songs", relativeTo: server)!, timeoutInterval: 20)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(person.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let at = Date().addingTimeInterval(60).ISO8601Format()
        request.httpBody = Data(#"[{"id":"\#(id)","body":"{}","updatedAt":"\#(at)","deleted":true}]"#.utf8)
        let done = expectation(description: "the server answers")
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 20)
        XCTAssertEqual(status, 200, "another device deletes the song")
    }

    /// The app reads the server as it comes back to the front, and the song editor then stops naming the song it is open on.
    private func hearsOfTheDelete(_ title: String, _ app: XCUIApplication) {
        let named = app.staticTexts["Editing · \(title)"]
        XCTAssertTrue(named.exists, "the song editor names \(title)")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(named.waitForNonExistence(timeout: 40), "the phone hears that \(title) was deleted")
        XCTAssertTrue(app.textViews["chart-editor"].exists, "with the song editor still open")
    }

    private func open(_ title: String, _ app: XCUIApplication) {
        app.section("Library").tap()
        openFromTheList(title, app)
    }

    /// Opens a song with the Library already up: on an iPad, picking Library again leaves the sidebar out, and the next tap only closes that.
    private func openFromTheList(_ title: String, _ app: XCUIApplication) {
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

    /// Ends the app's own session on the server. The app asks the server again as it comes back to the front.
    private func endTheAppsSignIn(_ app: XCUIApplication) throws {
        try endTheAppsSession()
        XCUIDevice.shared.press(.home)
        app.activate()
    }

    /// Ends it with the token the launch keeps in its data root (`FileSessionStorage`), and the app hears of it at its next request.
    private func endTheAppsSession() throws {
        let device = try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"], "a simulator")
        let apps = URL(fileURLWithPath: device).appendingPathComponent("Containers/Data/Application")
        let tokens = try FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil).compactMap {
            try? String(
                contentsOf: $0.appendingPathComponent("Library/Application Support/PraiseLineupTestRoots/\(dataRoot)/session-token"), encoding: .utf8)
        }
        XCTAssertEqual(tokens.count, 1, "the app keeps its session in this test's data root")
        XCTAssertEqual(api("DELETE", "me/session", token: tokens.first).0, 204, "the server ends the session")
    }

    private func saveOverWelcome(_ app: XCUIApplication, shot: String) -> [String] {
        XCTAssertTrue(app.buttons["I already have an account"].appears(within: 40), "the app goes back to Welcome")
        return saveInTheQuestion(app, shot: "\(shot)-asked-over-welcome")
    }

    /// Answers what the question said.
    @discardableResult private func saveInTheQuestion(_ app: XCUIApplication, shot: String) -> [String] {
        let save = question(app).buttons["Save"]
        XCTAssertTrue(save.appears(within: 40), "the app asks about the change")
        shoot(app, shot)
        let words = question(app).staticTexts.allElementsBoundByIndex.map(\.label)
        save.tap()
        XCTAssertTrue(question(app).waitForNonExistence(timeout: 5), "the question is answered")
        return words
    }

    private func saveOverWelcomeAndSignInAgain(_ app: XCUIApplication, shot: String) {
        _ = saveOverWelcome(app, shot: shot)
        signIn(app)
        open("Evening Song", app)
        XCTAssertTrue(app.waitUntilIdle(), "nothing waits to be sent")
        shoot(app, "\(shot)-signed-in-again")
    }

    private func chart(of church: String, _ leader: Session) -> String { songs(of: church, leader).first?["chordpro"] as? String ?? "" }

    /// The church's songs on the server that go by the leader's title.
    private func songs(of church: String, _ leader: Session) -> [[String: Any]] {
        apiRows("churches/\(church)/songs", token: leader.token).filter { $0["title"] as? String == "Evening Song" }
    }
}
