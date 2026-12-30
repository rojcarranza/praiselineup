// `LostGroupFormUITests` begins a post, a church event, a date and a Leave for one group, has the group's leader remove the person before Save, and
// reads from the server what the group the app opened next was given. It also takes away Ruth's role and the song she has in the song editor,
// and checks that she is offered no other library for it. Against the local server (`ios/Tools/with_local_server.sh`).

import XCTest

/// Intent (the ask in full): "A date, church event or post begun for one group is never saved into another group when the first
/// one is left or removed before Save." Ruth leads in New Life Church, Riverside Church and The Wanderers. She begins a form on
/// one group's page, its admin removes her, and she comes back to the app, which then opens New Life Church. New Life Church must be given
/// nothing. The date is begun in the band, since only a band's page has a form for one.
final class LostGroupFormUITests: UITestCase {
    private struct Group {
        var id: String
        var team: String
        /// The title of its page.
        var page: String
    }

    private var requests: LineupServer!
    private var ruth = "", ruthID = "", admin = ""
    private var newLife: Group!, riverside: Group!, wanderers: Group!
    private let words = "Bring a coat on Sunday"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let address = ProcessInfo.processInfo.environment["PL_FIRSTRUN_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PL_FIRSTRUN_SERVER is not set; run this through ios/Tools/with_local_server.sh")
        requests = LineupServer(address: try XCTUnwrap(URL(string: address)))
        admin = try account("Lea Leader").token
        let person = try account("Ruth Jansen")
        (ruth, ruthID) = (person.token, person.id)
        newLife = try group(["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"])
        riverside = try group(["name": "Riverside Church", "country": "Netherlands", "firstTeamName": "Riverside band"])
        wanderers = try group(["name": "The Wanderers", "kind": "band", "part": "Drums"])
    }

    // MARK: The server

    private var testIDs: [String: String] = [:]

    private func account(_ name: String) throws -> (token: String, id: String) {
        let id = "ui-lost-\(UUID().uuidString.prefix(8))"
        testIDs[name] = id
        let token = try requests.signIn(id, name: name)
        addTeardownBlock { [requests] in _ = try? requests?.change("DELETE", "me", token: token) }
        try requests.change("PATCH", "me", token: token, body: ["ageConfirmed16": true])
        return (token, try XCTUnwrap(requests.readObject("me", token: token)["id"] as? String))
    }

    /// A group of the admin's that Ruth joins as a leader.
    private func group(_ body: [String: Any]) throws -> Group {
        let made = try XCTUnwrap(requests.change("POST", "churches", token: admin, body: body) as? [String: Any])
        let id = try XCTUnwrap(made["id"] as? String)
        let team = try XCTUnwrap(rows("churches/\(id)/teams").first?["id"] as? String)
        let invite = try requests.change("POST", "churches/\(id)/invites", token: admin, body: ["teamID": team, "role": "leader"]) as? [String: Any]
        try requests.change("POST", "invites/\(XCTUnwrap(invite?["code"] as? String))/accept", token: ruth)
        return Group(id: id, team: team, page: try XCTUnwrap((body["firstTeamName"] ?? body["name"]) as? String))
    }

    private func rows(_ path: String) throws -> [[String: Any]] {
        try XCTUnwrap(requests.change("GET", path, token: admin) as? [[String: Any]], "GET \(path) answered no list")
    }

    // MARK: The phone

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    /// An alert exists before it has come up whole, so the picture kept is the first that the next one matches.
    private func shootAtRest(_ name: String) {
        var last = Data()
        for _ in 0..<20 {
            let now = XCUIScreen.main.screenshot().pngRepresentation
            if now == last { break }
            last = now
        }
        shoot(name)
    }

    private func waited(_ element: XCUIElement, _ message: String, within timeout: TimeInterval = 10, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(element.appears(within: timeout), message, line: line)
        return element
    }

    /// Ruth signed in, on the group's page.
    private func open(_ group: Group) throws -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                server: requests.address,
                arguments: [
                    "-myPart", "Drums", "-smallestTextSize", "14", "-appearance", "Light", "-plTestSignIn", testIDs["Ruth Jansen"]!, "-plTestName",
                    "Ruth Jansen",
                ]))
        waited(app.buttons["welcome-sign-in"], "Welcome offers Sign in", within: 20).tap()
        app.chooseSignIn()
        let groups = waited(app.section("Groups"), "signing in opens the app", within: 30)
        // The tabs are there while Welcome is still closing over them, and iOS drops a tap made before it has closed.
        app.waitUntilIdle()
        groups.tap()
        waited(app.buttons["group-\(group.id.uppercased())"], "Groups lists \(group.page)", within: 20).tap()
        _ = waited(app.navigationBars[group.page], "the page of \(group.page) opens", within: 20)
        app.waitUntilIdle()
        return app
    }

    /// The group's admin removes Ruth, and she leaves the app and comes back, which asks the server for her groups.
    private func lose(_ group: Group, in app: XCUIApplication) throws {
        try requests.change("DELETE", "churches/\(group.id)/members/\(ruthID)", token: admin)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended, "the app is left")
        app.activate()
        app.waitForSyncRound()
    }

    /// On an iPhone the form is still up, says why it cannot be saved and has its Save off. An iPad draws a group's page anew for the group that
    /// opens, so there the form goes with the page.
    private func expectLocked(_ save: XCUIElement, toldAbout name: String, in app: XCUIApplication, line: UInt = #line) {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            XCTAssertTrue(save.waitForNonExistence(timeout: 5), "the form went with its group's page", line: line)
            return
        }
        let told = waited(app.staticTexts["sheet-lock"], "the form says why it cannot be saved", line: line)
        XCTAssertEqual(told.label, "You are no longer in \(name), so this can't be saved.", line: line)
        XCTAssertTrue(save.exists, "the form is still up", line: line)
        XCTAssertFalse(save.isEnabled, "its Save is off", line: line)
    }

    /// Taps the form's Save where it is still up and takes a tap, then waits until nothing is on its way to the server.
    private func saveIfOffered(_ save: XCUIElement, in app: XCUIApplication) {
        if save.exists, save.isEnabled { save.tap() }
        app.waitUntilIdle()
    }

    func testAPostBegunForALostGroupReachesNoOtherGroup() throws {
        let app = try open(riverside)
        waited(app.buttons["New post"], "a leader can post").tap()
        let field = waited(app.descendants(matching: .any)["post-text"].firstMatch, "New post opens")
        XCTAssertTrue(app.standsAboveKeys(field, within: 5), "the keyboard is up")
        field.tap()
        field.typeText(words)
        shoot("post-begun")
        try lose(riverside, in: app)
        shoot("post-group-gone")
        let post = app.buttons["Post to Riverside band"]
        expectLocked(post, toldAbout: "Riverside Church", in: app)
        if field.exists { XCTAssertEqual(field.value as? String, words, "the words are still there to copy") }
        saveIfOffered(post, in: app)
        shoot("post-after-save")
        let posts = try rows("churches/\(newLife.id)/teams/\(newLife.team)/posts").compactMap { $0["body"] as? String }
        XCTAssertEqual(posts, [], "New Life Church was given Riverside's post")
    }

    func testAnEventBegunForALostGroupReachesNoOtherGroup() throws {
        let app = try open(riverside)
        app.buttons["Schedule"].tap()
        waited(app.buttons["new-church-event"], "a leader can add an event").tap()
        let title = waited(app.textFields.firstMatch, "New church event opens")
        title.tap()
        title.typeText(words)
        shoot("event-begun")
        try lose(riverside, in: app)
        shoot("event-group-gone")
        expectLocked(app.buttons["save-church-event"], toldAbout: "Riverside Church", in: app)
        saveIfOffered(app.buttons["save-church-event"], in: app)
        shoot("event-after-save")
        XCTAssertEqual(try rows("churches/\(newLife.id)/events").compactMap { $0["title"] as? String }, [], "New Life Church was given Riverside's event")
    }

    func testADateBegunForALostGroupReachesNoOtherGroup() throws {
        let app = try open(wanderers)
        app.buttons["Schedule"].tap()
        waited(app.buttons["plan-a-gig"], "a band's leader can plan a gig").tap()
        let place = waited(app.textFields.firstMatch, "New date opens")
        place.tap()
        place.typeText("De Kroeg")
        shoot("date-begun")
        try lose(wanderers, in: app)
        shoot("date-group-gone")
        expectLocked(app.buttons["save-date"], toldAbout: "The Wanderers", in: app)
        saveIfOffered(app.buttons["save-date"], in: app)
        shoot("date-after-save")
        XCTAssertEqual(try rows("churches/\(newLife.id)/sundays").compactMap { $0["serviceAt"] as? String }, [], "New Life Church was given the band's date")
    }

    /// The same cause in a sheet with nothing typed: Leave named whichever group was open when it was tapped.
    func testLeavingALostGroupLeavesNoOtherGroup() throws {
        let app = try open(riverside)
        app.buttons["Members"].tap()
        let leave = waited(app.buttons["leave-group"], "a member can leave")
        for _ in 0..<4 where !leave.isHittable { app.swipeUp() }
        leave.tap()
        _ = waited(app.buttons["leave-confirm"], "Leave opens")
        shoot("leave-begun")
        try lose(riverside, in: app)
        shoot("leave-group-gone")
        XCTAssertTrue(app.buttons["leave-confirm"].waitForNonExistence(timeout: 5), "Leave closed with its group")
        saveIfOffered(app.buttons["leave-confirm"], in: app)
        shoot("leave-after-tap")
        let mine = try XCTUnwrap(requests.change("GET", "churches", token: ruth) as? [[String: Any]])
        XCTAssertTrue(mine.contains { ($0["id"] as? String)?.lowercased() == newLife.id.lowercased() }, "Ruth was taken out of New Life Church")
    }

    /// Intent: "When a group's song is removed while a leader of several groups edits it, saving it again as a new song never puts the group's
    /// words in Mine or another group." Ruth no longer leads Riverside by the time she saves, so the app says why there is nowhere to save it.
    func testAGroupSongRemovedUnderTheEditorIsSavedInNoOtherLibrary() throws {
        let songs = "churches/\(riverside.id)/songs"
        let made = try requests.change(
            "POST", songs, token: admin,
            body: [
                "title": "Evening Hymn", "writers": "John Newton", "copyright": "Public domain", "key": "G", "tempo": 72, "timeSignature": "3/4",
                "chordpro": "{title: Evening Hymn}\n{key: G}\n\n{start_of_verse: Verse 1}\nA[G]bide with [G7]me\n{end_of_verse}",
            ])
        let song = try XCTUnwrap((made as? [String: Any])?["id"] as? String)
        let app = try open(riverside)
        app.section("Library").tap()
        waited(app.descendants(matching: .any)["library-\(riverside.id.uppercased())"].firstMatch, "the Library lists Riverside", within: 20).tap()
        let hymns = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND label CONTAINS 'Evening Hymn'"))
        waited(hymns.firstMatch, "the Library lists Riverside's hymn", within: 30).tap()
        _ = waited(app.buttons["Edit chart"], "the hymn opens", within: 20)
        app.openTextEditor()
        let chart = waited(app.textViews["chart-editor"], "the song editor opens")
        // Below the last line, so the words go after it.
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        chart.typeText("Zz")
        shoot("song-begun")

        try requests.change("PATCH", "churches/\(riverside.id)/members/\(ruthID)", token: admin, body: ["role": "member"])
        try requests.change("DELETE", "\(songs)/\(song)", token: admin)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended, "the app is left")
        app.activate()
        app.waitForSyncRound()
        app.buttons["Save"].firstMatch.tap()
        let removed = waited(app.alerts["This song was removed"], "Save says the song was removed")
        shootAtRest("song-removed")
        XCTAssertFalse(removed.buttons["Save as a new song"].exists, "Ruth is offered another library for Riverside's hymn")
        removed.buttons["Keep editing"].tap()
        XCTAssertTrue((chart.value as? String ?? "").contains("Zz"), "what Ruth typed is still in the editor")
        for group in [newLife!, riverside!, wanderers!] {
            let titles = try rows("churches/\(group.id)/songs").filter { $0["archived"] as? Bool != true }.compactMap { $0["title"] as? String }
            XCTAssertFalse(titles.contains("Evening Hymn"), "\(group.page) holds the hymn")
        }
    }
}
