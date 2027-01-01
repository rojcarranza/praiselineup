import XCTest

/// Intent (task PREB-27's goal): "After a leader in a church on the server adds a starter hymn in the lineup editor, its row stays
/// visible and editable once the sync has run." A real leader against a real server, named by PL_LINEUP_SERVER
/// (TEST_RUNNER_PL_LINEUP_SERVER to xcodebuild); skipped without it, so it runs on request. The slow-connection tests also need
/// ios/Tools/slow_proxy.py in front of that server and its rules file named by PL_SLOW_RULES, as with_local_server.sh sets up; with a
/// server named and no rules file they fail. Each test makes one test account and
/// deletes it again. The two under "A save the phone gave up on" own task PREB-32's goal: "A song save the phone repeats after its
/// 20-second timeout leaves one church song on the server, not two." The two under "A new Sunday's save the phone gave up on" own task
/// PREB-36's goal: "A new Sunday's save that the phone repeats after its 20-second timeout leaves one Sunday on the server, not several."
/// The three under "An open screen when the first save's answer renames the song" own task PREB-35's goal: "A song a leader has just
/// typed in a church on the server keeps showing its chart after the server answers its first save, instead of Song not found." The one
/// under "A refresh slower than the pull" owns task PLS-862's goal, quoted on it, the two under "Publish changes" issue #1195's, and the
/// three under "A question during a set" issue #1591's, the last of them with issue #1689's.
final class LineupServerGroupUITests: UITestCase {
    private var server: URL!
    private let env = ProcessInfo.processInfo.environment

    override func setUpWithError() throws {
        continueAfterFailure = false
        let address = env["PL_LINEUP_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PL_LINEUP_SERVER is not set; this journey only runs on request")
        server = URL(string: address)
    }

    // MARK: The server's own answer

    private var requests: LineupServer { LineupServer(address: server) }

    private func token(_ id: String, name: String) throws -> String { try requests.signIn(id, name: name) }

    private func remote(_ token: String) throws -> LineupServer.Holdings { try requests.holdings(token) }

    private func waitForServer(
        _ token: String, _ what: String, timeout: TimeInterval = 60, until: (LineupServer.Holdings) throws -> Bool
    ) throws {
        try requests.wait(token, what, timeout: timeout, until: until)
    }

    // MARK: The phone

    private func shoot(_ name: String) {
        guard let dir = env["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func launch(_ id: String, reset: Bool, route: String? = nil, push: String? = nil) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                server: server,
                arguments: [
                    "-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", id, "-plTestName", "Anna Visser",
                    "-showStarterSongs", "1",
                ] + (route.map { ["-plRoute", $0] } ?? []) + (push.map { ["-plOpenPush", $0] } ?? []), freshRoot: reset))
        return app
    }

    private func wait(_ element: XCUIElement, _ timeout: TimeInterval, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.appears(within: timeout), message, file: file, line: line)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// A leader with a new church on the server, on the lineup editor with no songs yet.
    private func leaderOnTheEditor(_ id: String) -> XCUIApplication {
        let app = launch(id, reset: true)
        wait(app.staticTexts["Your songs, in your key, ready to play."], 30, "a fresh app opens on Welcome")
        app.buttons["Get started"].tap()
        app.buttons["choice-church"].tap()
        wait(app.staticTexts["Create a church"], 30, "signing in leads to Create a church")
        for (name, text) in [("church-name", "New Life Church"), ("church-country", "Netherlands")] {
            let f = app.textFields[name]
            f.tap()
            if let old = f.value as? String, !old.isEmpty, old != name { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            f.typeText(text)
        }
        app.staticTexts["Create a church"].tap()
        app.buttons["I am 16 or older"].tap()
        app.buttons["Sign in and create"].tap()
        app.chooseSignIn()
        wait(app.staticTexts["Invite your team"], 30, "a new church shows its invite")
        app.buttons["Done"].tap()
        wait(app.buttons["Build setlist"], 30, "a new church has no lineup yet")
        app.buttons["Build setlist"].tap()
        wait(app.buttons["Add from library"], 15, "the lineup editor opens")
        return app
    }

    /// A leader's church on the server, made before the phone signs in to it.
    private func churchMadeAhead(_ id: String) throws -> (session: String, church: String) {
        deleteAccount(id)
        let session = try token(id, name: "Anna Visser")
        try requests.change("PATCH", "me", token: session, body: ["ageConfirmed16": true])
        let made = try requests.change(
            "POST", "churches", token: session, body: ["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"])
        return (session, try XCTUnwrap((made as? [String: Any])?["id"] as? String))
    }

    /// A fresh app signed in to the church `churchMadeAhead` made, on the Library.
    private func leaderOnTheLibrary(_ id: String) -> XCUIApplication {
        let app = launch(id, reset: true)
        wait(app.buttons["I have an invite code"], 30, "a fresh app opens on Welcome")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        // On an iPad, `section` brings out the sidebar with the Show Sidebar button of the page on screen, so it waits for that page.
        wait(app.navigationBars["This Sunday"], 30, "signing in opens the church on This Sunday")
        let library = app.section("Library")
        wait(library, 10, "the app offers the Library")
        library.tap()
        return app
    }

    private func add(_ id: String, titled title: String, _ app: XCUIApplication) {
        app.buttons["Add from library"].tap()
        app.searchSongSheet(title)
        let row = element(app, id)
        wait(row, 15, "the library offers \(id)")
        row.tap()
    }

    /// The row's id names the song. A starter hymn's row id becomes the church song's server id once the sync has run.
    private func rowWithServerID(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier MATCHES 'lineup-[0-9A-Fa-f-]{36}'")).firstMatch
    }

    /// The row of the song titled `title` once the sync has run: its id names the church song's server id, as `server`'s lineup has it.
    private func syncedRow(_ app: XCUIApplication, _ title: String, _ server: LineupServer.Holdings) -> XCUIElement {
        app.buttons["lineup-\(server.lineup.first { $0.title == title }?.songID.uppercased() ?? "missing from the server: \(title)")"]
    }

    /// The slow proxy's rules file. A run that names a server has to name it too (`with_local_server.sh` does), so a slow-connection test
    /// fails without it rather than skipping.
    private func slowRules() throws -> String {
        try XCTUnwrap(env["PL_SLOW_RULES"], "PL_SLOW_RULES is not set; run the server suites through ios/Tools/with_local_server.sh")
    }

    /// Holds requests matching `rule` until the next call. A hold under the app's 20-second timeout slows the request; one past it ends
    /// the request on the phone while the proxy still lets it reach the server. A hold `until-released` keeps the request on its way
    /// until the next call takes the rule away, however long the steps in between take: the proxy keeps the phone waiting past its
    /// timeout, and sends the request on at that call. The proxy's list of held requests is emptied first, so it names only requests
    /// this rule holds.
    private func hold(_ rule: String) throws {
        let file = try slowRules()
        try "".write(toFile: file + ".held", atomically: true, encoding: .utf8)
        try rule.write(toFile: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? "".write(toFile: file, atomically: true, encoding: .utf8) }
    }

    /// Waits until the server has answered every request the proxy held, such as a try the phone gave up on.
    private func waitUntilHeldRequestsReachedTheServer(timeout: TimeInterval = 120, file: StaticString = #filePath, line: UInt = #line) throws {
        let inFlight = try slowRules() + ".inflight"
        let landed = NSPredicate { _, _ in
            (Int((try? String(contentsOfFile: inFlight, encoding: .utf8)) ?? "0") ?? 0) == 0
        }
        let done = XCTNSPredicateExpectation(predicate: landed, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: timeout), .completed, "a request the proxy held never reached the server", file: file, line: line)
    }

    /// Waits until the proxy holds a request whose `METHOD path` matches `request`: it has left the phone and its hold has started.
    private func waitUntilHeld(_ request: String, _ what: String, timeout: TimeInterval = 30, file: StaticString = #filePath, line: UInt = #line) throws {
        let list = try slowRules() + ".held"
        let pattern = try Regex(request)
        let held = NSPredicate { _, _ in
            ((try? String(contentsOfFile: list, encoding: .utf8)) ?? "").split(separator: "\n").contains { $0.contains(pattern) }
        }
        let listed = XCTNSPredicateExpectation(predicate: held, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [listed], timeout: timeout), .completed, "the proxy never held \(what)", file: file, line: line)
    }

    private func deleteAccount(_ id: String) {
        addTeardownBlock { [self] in
            // Cleanup only: a fault here says nothing about what the test checked.
            _ = try? requests.change("DELETE", "me", token: token(id, name: "Anna Visser"))
        }
    }

    /// The song rows on screen whose title starts with `title`: an iPad shows more than the open library's rows.
    private func songRows(_ app: XCUIApplication, titled title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND label CONTAINS %@", title))
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// What a swipe scrolls in the song editor: the screen on an iPhone. On an iPad the screen's middle is the Library's column.
    private func editorScroller(_ app: XCUIApplication) -> XCUIElement {
        isPad ? app.scrollViews.containing(.textView, identifier: "chart-editor").firstMatch : app
    }

    /// Add song, Create a song, Write it: Evening Hymn at 72 BPM, ready to save.
    private func typeEveningHymn(_ app: XCUIApplication) {
        app.openWriteIt()
        let chart = app.textViews["chart-editor"]
        wait(chart, 15, "the song editor opens")
        let copyright = app.textFields["Public domain, or © and the publisher"]
        for _ in 0..<6 where !copyright.isHittable { editorScroller(app).swipeUp() }
        copyright.tap()
        // The shared steps wait for the keys to come back after typing, so the swipes that follow move a page that is standing still,
        // and bring the whole chart editor below the bar: a sliver of it under the bar counts as hittable, but a tap there misses it.
        app.type("Public domain", into: copyright)
        app.revealBelowTheBar(chart, bar: app.navigationBars["New song"], scroller: editorScroller(app))
        chart.tap()
        chart.typeText(
            "{title: Evening Hymn}\n{lyricist: John Newton}\n{key: G}\n{tempo: 72}\n{time: 3/4}\n{start_of_verse}\nA[G]bide with [G7]me\n{end_of_verse}\n")
    }

    /// In the open song editor: the tempo one step up, then Save.
    private func raiseTheTempoAndSave(_ app: XCUIApplication) {
        let tempo = element(app, "editor-tempo")
        for _ in 0..<6 where !(tempo.exists && tempo.isHittable) { editorScroller(app).swipeUp() }
        app.buttons["Increase"].tap()
        app.buttons["Save"].tap()
    }

    // MARK: The journey

    func testAStarterHymnKeepsItsRowThroughEverySyncAndStaysEditable() throws {
        let id = "lineup-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")

        // Add a starter hymn: its row shows at once, under its bundled id.
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        shoot("1-just-added")

        // The sync runs: the hymn is a church song on the server and the row now carries that song's id.
        try waitForServer(session, "All Hail the Power of Jesus' Name as a church song in the lineup") {
            $0.lineup.map(\.title) == ["All Hail the Power of Jesus' Name"]
        }
        let row = rowWithServerID(app)
        wait(row, 30, "the row did not take the church song's id; before PREB-27's fix it disappeared here")
        XCTAssertEqual(row.identifier, "lineup-\(try remote(session).lineup[0].songID.uppercased())", "the row is the server's church song")
        XCTAssertTrue(app.buttons["Remove All Hail the Power of Jesus' Name"].exists, "the row's controls are there")
        XCTAssertTrue(app.staticTexts["All Hail the Power of Jesus' Name"].isHittable, "the row is on screen")
        shoot("2-after-first-sync")

        // A later round pulls the server's copy over the store: the 30-second loop.
        app.waitForSyncRound()
        XCTAssertTrue(app.staticTexts["Songs · 1"].exists && app.staticTexts["All Hail the Power of Jesus' Name"].isHittable, "a later pull took the row away")
        shoot("3-after-a-later-pull")

        // Editable: this Sunday's tempo, two steps up from its own 90, reaches the server under the church song's id.
        row.tap()
        wait(app.buttons["Save for this Sunday"], 15, "the song's sheet did not open")
        app.buttons["Increase"].tap()
        app.buttons["Increase"].tap()
        shoot("4-editing-after-sync")
        app.buttons["Save for this Sunday"].tap()
        wait(app.staticTexts["92 BPM"], 10, "the row did not show this Sunday's tempo")
        try waitForServer(session, "this Sunday's tempo 92") { $0.lineup.first?.tempo == 92 }
        XCTAssertTrue(app.staticTexts["92 BPM"].exists, "the tempo went away after the sync")

        // A second starter hymn into a Sunday the server already knows, moved above the first.
        add("add-mighty-fortress", titled: "A Mighty Fortress", app)
        wait(app.staticTexts["Songs · 2"], 10, "the second song is counted")
        try waitForServer(session, "both songs") { $0.lineup.count == 2 }
        // Both rows now carry their church songs' ids, not the bundled lineup-mighty-fortress and lineup-all-hail.
        let both = try remote(session)
        let fortress = syncedRow(app, "A Mighty Fortress Is Our God", both)
        wait(fortress, 10, "the second song's row took the church song's id")
        fortress.press(forDuration: 1.0, thenDragTo: syncedRow(app, "All Hail the Power of Jesus' Name", both), withVelocity: .slow, thenHoldForDuration: 0.5)
        try waitForServer(session, "the new order") { $0.lineup.map(\.title) == ["A Mighty Fortress Is Our God", "All Hail the Power of Jesus' Name"] }
        XCTAssertTrue(
            app.staticTexts["A Mighty Fortress Is Our God"].frame.minY < app.staticTexts["All Hail the Power of Jesus' Name"].frame.minY,
            "the rows follow the server's order")
        shoot("5-two-songs-reordered")

        // Remove and add back: the hymn is now a church song and is offered under its server id.
        app.buttons["Remove All Hail the Power of Jesus' Name"].tap()
        wait(app.staticTexts["Songs · 1"], 10, "the song came out")
        try waitForServer(session, "one song") { $0.lineup.map(\.title) == ["A Mighty Fortress Is Our God"] }
        app.buttons["Add from library"].tap()
        // The sheet draws only the rows near its top, so the church's copy is found by searching for its title.
        let search = app.textFields["Title, artist or key"]
        wait(search, 10, "Add from library did not open")
        search.tap()
        search.typeText("All Hail")
        let offered = app.descendants(matching: .any).matching(NSPredicate(format: "identifier MATCHES 'add-[0-9A-Fa-f-]{36}'")).firstMatch
        wait(offered, 15, "the church's copy of the hymn is offered")
        offered.tap()
        wait(app.staticTexts["Songs · 2"], 10, "the song came back")
        try waitForServer(session, "both songs again") { $0.lineup.map(\.title) == ["A Mighty Fortress Is Our God", "All Hail the Power of Jesus' Name"] }
        XCTAssertEqual(
            Set(try remote(session).songs.values), ["A Mighty Fortress Is Our God", "All Hail the Power of Jesus' Name"], "no duplicate church song was made")

        // Publish; the rows stay through the sync that follows.
        let publish = app.buttons["Publish and notify the team"]
        if !publish.isHittable { app.swipeUp() }
        publish.tap()
        wait(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Published to your church'")).firstMatch, 10, "the lineup is published")
        try waitForServer(session, "the published lineup") { $0.published }
        Thread.sleep(forTimeInterval: 3)
        for _ in 0..<3 where !app.staticTexts["Songs · 2"].isHittable { app.swipeDown() }
        XCTAssertTrue(
            app.staticTexts["A Mighty Fortress Is Our God"].exists && app.staticTexts["All Hail the Power of Jesus' Name"].exists, "publishing took a row away")
        shoot("6-published-after-sync")

        // Reopened from This Sunday, the rows are there.
        app.navigationBars.buttons.firstMatch.tap()
        wait(app.staticTexts["Setlist · 2 songs"], 15, "This Sunday shows the lineup")
        shoot("7-this-sunday")
        let edit = app.buttons["Edit setlist"]
        wait(edit, 10, "This Sunday offers Edit setlist")
        edit.tap()
        wait(app.buttons["Remove All Hail the Power of Jesus' Name"], 15, "the reopened editor shows the hymn's row")
        XCTAssertTrue(app.buttons["Remove A Mighty Fortress Is Our God"].exists, "the reopened editor shows the other row")
        shoot("8-reopened")
        app.terminate()

        // Closed and opened again without the reset: the saved copy still has the rows.
        let again = launch(id, reset: false)
        if again.buttons["I have an invite code"].appears(within: 6) {
            again.buttons["I have an invite code"].tap()
            again.signInFromInviteCode()
        }
        wait(again.navigationBars["This Sunday"], 30, "the kept session opens on This Sunday")
        again.terminate()
        let editor = launch(id, reset: false, route: "lineup-editor")
        wait(editor.buttons["Remove All Hail the Power of Jesus' Name"], 30, "after a relaunch the editor shows the hymn's row")
        XCTAssertTrue(editor.buttons["Remove A Mighty Fortress Is Our God"].exists)
        XCTAssertTrue(editor.staticTexts["Songs · 2"].exists)
        shoot("9-relaunched")
    }

    /// A slow connection: the proxy holds the song's first save while the leader opens the row, so the sheet is open when the sync
    /// renames the hymn.
    func testTheSheetOpenWhenTheSyncRenamesTheHymnStaysEditable() throws {
        let id = "lineup-sheet-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        try hold("\(Self.firstSave) until-released")
        add("add-all-hail", titled: "All Hail the Power", app)
        let row = element(app, "lineup-all-hail")
        wait(row, 10, "the row is there before the sync")
        try waitUntilHeld(Self.firstSave, "the hymn's first save")
        row.tap()
        wait(app.buttons["Save for this Sunday"], 15, "the song's sheet opens")
        XCTAssertTrue(try remote(session).lineup.isEmpty, "the sheet opened before the hymn's first save reached the server")
        app.buttons["Increase"].tap()
        shoot("sheet-1-open-before-rename")
        try hold("")
        try waitForServer(session, "the church song in the lineup") { $0.lineup.map(\.title) == ["All Hail the Power of Jesus' Name"] }
        let lineupSong = try remote(session).lineup[0].id
        Thread.sleep(forTimeInterval: 2)
        shoot("sheet-2-open-after-rename")
        XCTAssertTrue(app.buttons["Save for this Sunday"].exists, "the open sheet emptied when the sync renamed the hymn")
        app.buttons["Increase"].tap()
        shoot("sheet-3-edited-after-rename")
        app.buttons["Save for this Sunday"].tap()
        wait(app.staticTexts["92 BPM"], 10, "the edit made across the rename was lost")
        try waitForServer(session, "this Sunday's tempo 92") { $0.lineup.first?.tempo == 92 }
        XCTAssertEqual(try remote(session).lineup.first?.id, lineupSong, "the song keeps its place in the lineup, which ready marks name")
        XCTAssertTrue(app.buttons["Remove All Hail the Power of Jesus' Name"].exists, "the row is there after the save")
        shoot("sheet-4-saved")
    }

    /// A slow connection: the proxy holds the lineup's save while the leader adds a second hymn. The row added during that save stays.
    func testAHymnAddedWhileTheLineupIsBeingSavedKeepsItsRow() throws {
        let id = "lineup-add-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        let lineupSave = "PUT /churches/[^/]+/sundays/[^/]+/songs$"
        try hold("\(lineupSave) until-released")
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        // The hymn has become a church song, so the lineup's save, with it alone, is on its way and held until this test lets it go.
        try waitUntilHeld(lineupSave, "the lineup's save")
        add("add-mighty-fortress", titled: "A Mighty Fortress", app)
        wait(app.staticTexts["Songs · 2"], 10, "the second song is counted")
        XCTAssertTrue(try remote(session).lineup.isEmpty, "the second hymn went in before the first save reached the server")
        shoot("add-1-second-hymn-during-save")
        // The held save answers. The next lineup save, with both hymns, is held 17 seconds, so the rows are read between the two answers.
        try hold("\(lineupSave) 17")
        try waitUntilHeld(lineupSave, "the second lineup save")
        shoot("add-2-after-first-save")
        XCTAssertTrue(app.staticTexts["Songs · 2"].exists, "the hymn added during the save went away")
        XCTAssertTrue(app.buttons["Remove A Mighty Fortress Is Our God"].exists, "the hymn added during the save has no row")
        try waitForServer(session, "both songs") { $0.lineup.map(\.title) == ["All Hail the Power of Jesus' Name", "A Mighty Fortress Is Our God"] }
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(
            app.staticTexts["Songs · 2"].exists && app.buttons["Remove A Mighty Fortress Is Our God"].exists, "the rows stay after the second save's pull")
        shoot("add-3-after-sync")
    }

    // MARK: Publish changes

    /// Intent (issue #1195): once a leader has edited a published setlist and taps Publish changes, the app takes them back to the page
    /// they opened the editor from. Only a church on a server offers Publish changes: there an edit to a published setlist waits until the
    /// leader publishes it again.
    func testPublishChangesTakesTheLeaderBackToThisSunday() throws {
        let id = "lineup-republish-\(UUID().uuidString.prefix(8))"
        let (app, session) = try leaderAfterTheFirstPublish(id)

        // Back on This Sunday, the leader opens the published setlist again to change it.
        app.buttons["BackButton"].tap()
        let editSetlist = app.buttons["Edit setlist"]
        wait(editSetlist, 15, "This Sunday offers Edit setlist")
        editSetlist.tap()
        let publishChanges = try takeOutAllHail(app, session)
        shoot("republish-1-edited")

        // Publish changes publishes the edit and goes back to This Sunday, where the editor was opened.
        publishChanges.tap()
        let closed = app.buttons["Add from library"].waitForNonExistence(timeout: 10)
        shoot("republish-2-after-publish-changes")
        XCTAssertTrue(closed, "Publish changes left the leader on the setlist editor")
        XCTAssertTrue(editSetlist.exists, "This Sunday did not come back after the editor closed")
        XCTAssertFalse(app.staticTexts["All Hail the Power of Jesus' Name"].exists, "This Sunday still lists the song the edit took out")
        try waitForServer(session, "the edited setlist published") { $0.published && $0.lineup.map(\.title) == ["A Mighty Fortress Is Our God"] }

        // Opened again, the editor shows the edited setlist published.
        editSetlist.tap()
        wait(publishedNote(app), 15, "the reopened editor does not show the setlist published")
        XCTAssertTrue(app.staticTexts["Songs · 1"].exists, "the reopened editor lost the edit")
        shoot("republish-3-reopened")
    }

    /// The same intent from a date's page, the other page the editor opens from: a leader of one church reaches it from a push about
    /// that date, and its Edit setlist shows the editor over the page itself.
    func testPublishChangesTakesTheLeaderBackToTheDatesPage() throws {
        let id = "lineup-republish-date-\(UUID().uuidString.prefix(8))"
        let (editor, session) = try leaderAfterTheFirstPublish(id)
        let sunday = try remote(session).sundayID
        editor.terminate()

        // The same data root keeps the leader's session, so the next launch opens signed in and the push can open its page.
        // A tapped push about the date opens its page, where the leader opens the published setlist to change it.
        let app = launch(id, reset: false, push: #"{"aps":{"alert":{"body":"Rota changed for New Life Church"}},"kind":"rota","sundayID":"\#(sunday)"}"#)
        let datePage = app.buttons["edit-date"]
        wait(datePage, 30, "the tapped push did not open the date's page")
        let editSetlist = app.buttons["edit-setlist"]
        wait(editSetlist, 10, "the date's page offers Edit setlist")
        editSetlist.tap()
        let publishChanges = try takeOutAllHail(app, session)
        shoot("republish-date-1-edited")

        // Publish changes publishes the edit and goes back to the date's page.
        publishChanges.tap()
        let closed = app.buttons["Add from library"].waitForNonExistence(timeout: 10)
        shoot("republish-date-2-after-publish-changes")
        XCTAssertTrue(closed, "Publish changes left the leader on the setlist editor")
        XCTAssertTrue(datePage.exists && editSetlist.exists, "the date's page did not come back after the editor closed")
        let edited = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Setlist · 1 song'")).firstMatch
        XCTAssertTrue(edited.exists, "the date's page does not show the edited setlist")
        try waitForServer(session, "the edited setlist published") { $0.published && $0.lineup.map(\.title) == ["A Mighty Fortress Is Our God"] }
    }

    /// A leader of a new church on the server, still on the editor after publishing a setlist of two hymns, and their session. The first
    /// publish keeps the editor open, with its note.
    private func leaderAfterTheFirstPublish(_ id: String) throws -> (XCUIApplication, String) {
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the first song is counted")
        add("add-mighty-fortress", titled: "A Mighty Fortress", app)
        wait(app.staticTexts["Songs · 2"], 10, "the second song is counted")
        try waitForServer(session, "both songs") { $0.lineup.count == 2 }
        let publish = app.buttons["Publish and notify the team"]
        if !publish.isHittable { app.swipeUp() }
        publish.tap()
        wait(publishedNote(app), 15, "the first publish did not show its note on the editor")
        try waitForServer(session, "the published setlist") { $0.published }
        return (app, session)
    }

    private func publishedNote(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Published to your church'")).firstMatch
    }

    /// On the editor of the published setlist, the leader takes out All Hail. The edit keeps the editor open and waits for Publish
    /// changes, which this returns.
    private func takeOutAllHail(_ app: XCUIApplication, _ session: String) throws -> XCUIElement {
        let remove = app.buttons["Remove All Hail the Power of Jesus' Name"]
        wait(remove, 15, "Edit setlist opens the published setlist")
        remove.tap()
        let publishChanges = app.buttons["Publish changes"]
        wait(publishChanges, 10, "the edit to the published setlist did not offer Publish changes")
        try waitForServer(session, "the edit waiting") { !$0.published && $0.lineup.count == 1 }
        XCTAssertTrue(app.buttons["Add from library"].exists, "the edit closed the editor")
        if !publishChanges.isHittable { app.swipeUp() }
        return publishChanges
    }

    // MARK: A save the phone gave up on

    /// A song's save held past the app's 20-second timeout: the phone gives up and keeps it to send again, and then the server stores it.
    private static let pastTheTimeout = "POST /churches/[^/]+/songs$ 22"

    /// From the lineup editor to the Library's church songs. On an iPad, landscape shows the sidebar beside them.
    private func openChurchSongs(_ app: XCUIApplication) {
        if isPad {
            XCUIDevice.shared.orientation = .landscapeLeft
            addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
            // Turned from upright on the setlist editor, an iPad does not always bring This Sunday's sidebar back: some turns leave it
            // tucked away behind Show Sidebar, which the shared step presses first, as a person would.
            let row = app.section("Library")
            wait(row, 15, "the sidebar offers the Library")
            row.tap()
        } else {
            app.navigationBars.buttons.firstMatch.tap()
            let tab = app.tabBars.buttons["Library"]
            wait(tab, 15, "the Library's tab is there")
            tab.tap()
        }
        // A church of one group opens its Library on the church's own songs.
        wait(app.buttons["library-back"], 15, "the Library opens on the church's songs")
    }

    func testASongSaveRepeatedAfterTheAppsTimeoutLeavesOneChurchSong() throws {
        let id = "lineup-repeat-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        try hold(Self.pastTheTimeout)
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        try waitForServer(session, "the hymn's first save", timeout: 60) { $0.songs.values.contains("All Hail the Power of Jesus' Name") }
        XCTAssertTrue(try remote(session).lineup.isEmpty, "the phone already has the answer to its first save")
        shoot("repeat-1-first-save-stored-phone-gave-up")

        // The next try is answered at once. A try already at the proxy still reaches the server first, so this can be the third save.
        try hold("")
        try waitForServer(session, "the hymn in the lineup", timeout: 120) { $0.lineup.map(\.title) == ["All Hail the Power of Jesus' Name"] }
        try waitUntilHeldRequestsReachedTheServer()
        wait(app.buttons["Remove All Hail the Power of Jesus' Name"], 30, "the row is there after the sync")

        // What a person sees: the Library lists the hymn once among the church's songs. The round after the sync brings any other copy.
        openChurchSongs(app)
        app.waitForSyncRound()
        shoot("repeat-2-library")
        let after = try remote(session)
        XCTAssertEqual(after.songs.values.sorted(), ["All Hail the Power of Jesus' Name"], "the repeated save made another church song")
        XCTAssertEqual(after.lineup.first.map(\.songID), after.songs.keys.first, "the lineup uses the one church song")
        XCTAssertEqual(songRows(app, titled: "All Hail").count, 1, "the Library lists the church's song more than once")
    }

    /// The server answers a repeat with the copy it stored, which is older than an edit made after the phone gave up. That edit stays.
    func testAnEditMadeAfterTheAppsTimeoutReachesTheOneChurchSong() throws {
        let id = "lineup-edit-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        openChurchSongs(app)
        typeEveningHymn(app)

        try hold(Self.pastTheTimeout)
        app.buttons["Save"].tap()
        wait(app.buttons["Key, G"], 15, "the new song's chart opens")
        try waitForServer(session, "the song's first save", timeout: 60) { $0.songs.values.contains("Evening Hymn") }
        XCTAssertEqual(try remote(session).tempos.values.first, 72, "the first save has the tempo as first typed")

        // The phone has given up on that save. The leader edits the song, then the next try is answered at once.
        app.openTextEditor()
        raiseTheTempoAndSave(app)
        wait(app.staticTexts["John Newton · 3/4 · 73 BPM"], 15, "the edit shows on the chart")
        shoot("edit-1-edited-after-phone-gave-up")
        try hold("")

        try waitForServer(session, "the edited tempo", timeout: 120) { $0.tempos.values.contains(73) }
        try waitUntilHeldRequestsReachedTheServer()
        let after = try remote(session)
        XCTAssertEqual(after.songs.values.sorted(), ["Evening Hymn"], "the repeated save made another church song")
        XCTAssertEqual(after.tempos.values.sorted(), [73], "the server's older copy replaced the edit")

        // What a person sees: the Library lists the song once at the edited tempo. The round after the sync brings any other copy.
        app.navigationBars.buttons.firstMatch.tap()
        wait(app.buttons["library-back"], 15, "the Library opens on the church's songs")
        app.waitForSyncRound()
        shoot("edit-2-library")
        XCTAssertEqual(songRows(app, titled: "Evening Hymn").count, 1, "the Library lists the church's song more than once")
        XCTAssertTrue(app.staticTexts["John Newton · 3/4 · 73 BPM"].exists, "the Library lost the edit")
    }

    // MARK: A new Sunday's save the phone gave up on

    /// A new Sunday's save held past the app's 20-second timeout: the phone gives up and keeps it to send again, and then the server stores it.
    private static let sundayPastTheTimeout = "POST /churches/[^/]+/sundays$ 22"

    /// From This Sunday to the Schedule.
    private func openSchedule(_ app: XCUIApplication) {
        wait(app.buttons["See schedule"], 15, "This Sunday offers the schedule")
        app.buttons["See schedule"].tap()
        wait(app.navigationBars["Schedule"], 15, "the Schedule opens")
    }

    /// The Schedule shows each Sunday as one card.
    private func scheduleCards(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'service-'")).count
    }

    func testASundaySaveRepeatedAfterTheAppsTimeoutLeavesOneSundayThatPublishingReaches() throws {
        let id = "lineup-sunday-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        try hold(Self.sundayPastTheTimeout)
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        try waitForServer(session, "the Sunday's first save", timeout: 60) { !$0.sundays.isEmpty }
        XCTAssertEqual(try remote(session).sundays.map(\.songs), [0], "the phone already has the answer to its first save")

        // The next try is answered at once. A try already at the proxy still reaches the server first, so this can be the third save.
        try hold("")
        try waitForServer(session, "the hymn in the lineup", timeout: 120) { $0.sundays.contains { $0.songs == 1 } }
        try waitUntilHeldRequestsReachedTheServer()
        wait(app.buttons["Remove All Hail the Power of Jesus' Name"], 30, "the row is there after the sync")

        let publish = app.buttons["Publish and notify the team"]
        for _ in 0..<4 where !publish.isHittable { app.swipeUp() }
        publish.tap()
        wait(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Published to your church'")).firstMatch, 10, "the lineup is published")
        try waitForServer(session, "the published lineup") { $0.sundays.contains(where: \.published) }

        // What a person sees: the Schedule lists this Sunday once. The round after the sync brings any other copy.
        app.navigationBars.buttons.firstMatch.tap()
        openSchedule(app)
        app.waitForSyncRound()
        shoot("sunday-repeat-schedule")
        let after = try remote(session).sundays
        XCTAssertEqual(after.count, 1, "the repeated save made another Sunday: \(after)")
        XCTAssertEqual(after.first?.songs, 1, "the one Sunday has the lineup")
        XCTAssertEqual(after.first?.published, true, "publishing reached the one Sunday")
        XCTAssertEqual(scheduleCards(app), 1, "the Schedule lists the Sunday more than once")
    }

    /// The server answers a repeat with the copy it stored, which is older than a script note typed after the phone gave up. That note stays.
    func testAScriptNoteTypedAfterTheAppsTimeoutReachesTheOneSunday() throws {
        let id = "lineup-sunday-note-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        try hold(Self.sundayPastTheTimeout)
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        try waitForServer(session, "the Sunday's first save", timeout: 60) { !$0.sundays.isEmpty }
        XCTAssertEqual(try remote(session).sundays.map(\.scriptNote), [""], "the first save went before the note")

        // The phone has given up on that save. The leader types a note, then the next try is answered at once.
        let note = element(app, "Pray after the second song, then keys pad into the next.")
        for _ in 0..<4 where !note.isHittable { app.swipeUp() }
        note.tap()
        note.typeText("Pray first")
        try hold("")

        try waitForServer(session, "the script note", timeout: 120) { $0.sundays.contains { $0.scriptNote == "Pray first" } }
        try waitUntilHeldRequestsReachedTheServer()

        // What a person sees: This Sunday keeps the note through the round after the sync, and the Schedule lists this Sunday once.
        app.navigationBars.buttons.firstMatch.tap()
        app.waitForSyncRound()
        shoot("sunday-note-this-sunday")
        let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Pray first'")).firstMatch
        XCTAssertTrue(shown.exists, "This Sunday lost the note")
        openSchedule(app)
        shoot("sunday-note-schedule")
        XCTAssertEqual(
            try remote(session).sundays.map(\.scriptNote), ["Pray first"],
            "the repeated save made another Sunday, or the server's older copy replaced the note")
        XCTAssertEqual(scheduleCards(app), 1, "the Schedule lists the Sunday more than once")
    }

    // MARK: An open screen when the first save's answer renames the song

    /// A song's first save. A test that opens a screen while it is on its way holds it until released, not for some seconds under the
    /// app's 20-second timeout: on an iPad the keys going down at Save can leave XCTest's count of running animations stuck, and each
    /// later tap then waits 60 seconds for the app to idle, so the editor opened five minutes after Save in the nightly run of 10
    /// December 2026, long after a 17-second hold had ended (`ios/README.md`).
    private static let firstSave = "POST /churches/[^/]+/songs$"

    /// The chart opens under the song's local id, and the first save's answer gives the song the server's id. No slow connection is
    /// needed. The chart stays, its dock saves this person's setting on the church song, and Edit changes that one song.
    func testATypedSongKeepsItsChartAfterItsFirstSave() throws {
        let id = "lineup-chart-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        openChurchSongs(app)
        typeEveningHymn(app)
        app.buttons["Save"].tap()
        // On a good connection the answer comes within seconds of Save, as soon as this test can look at the chart.
        try waitForServer(session, "the song's first save") { $0.songs.values.contains("Evening Hymn") }
        let blank = app.staticTexts["Song not found"].appears(within: 5)
        shoot("chart-1-after-first-save")
        XCTAssertFalse(blank, "the chart went blank when the first save's answer gave the song the server's id")
        wait(app.buttons["Key, G"], 15, "the chart lost its dock")
        XCTAssertTrue(app.staticTexts["Evening Hymn"].exists, "the chart lost its title")

        app.buttons["Lyrics"].tap()
        wait(app.staticTexts["Lyrics only"], 5, "the chart shows lyrics only")
        try waitForServer(session, "the lyrics-only setting") { server in
            try requests.readObject("churches/\(server.church)/songs/\(server.songs.keys.first ?? "")/prefs", token: session)["lyricsOnly"] as? Bool
                == true
        }

        app.openTextEditor()
        raiseTheTempoAndSave(app)
        wait(app.staticTexts["John Newton · 3/4 · 73 BPM"], 15, "the edit shows on the chart")
        shoot("chart-2-edited")
        try waitForServer(session, "the edited tempo") { $0.tempos.values.contains(73) }
        XCTAssertEqual(try remote(session).songs.values.sorted(), ["Evening Hymn"], "the edit made another church song")
        XCTAssertTrue(app.staticTexts["Lyrics only"].exists, "the chart lost this person's setting")

        if !isPad { app.navigationBars.buttons.firstMatch.tap() }
        let songs = songRows(app, titled: "Evening Hymn")
        wait(songs.firstMatch, 15, "the Library lists the song")
        XCTAssertEqual(songs.count, 1, "the Library lists the song more than once")
        shoot("chart-3-library")
    }

    /// The leader opens Edit while the first save is on its way, so the answer renames the song under the open editor. Its Save changes
    /// that one song rather than making a new one.
    func testAnEditorOpenWhenTheFirstSaveAnswersChangesTheOneSong() throws {
        let id = "lineup-open-editor-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        openChurchSongs(app)
        typeEveningHymn(app)
        try hold("\(Self.firstSave) until-released")
        app.buttons["Save"].tap()
        wait(app.buttons["Key, G"], 15, "the new song's chart opens")
        try waitUntilHeld(Self.firstSave, "the song's first save")
        app.openTextEditor()
        wait(app.textViews["chart-editor"], 15, "the song editor opens")
        XCTAssertTrue(try remote(session).songs.isEmpty, "the editor opened after the first save reached the server")

        try hold("")
        try waitForServer(session, "the song's first save") { $0.songs.values.contains("Evening Hymn") }
        Thread.sleep(forTimeInterval: 2)  // the answer reaches the phone
        shoot("editor-1-open-after-first-save")
        raiseTheTempoAndSave(app)
        wait(app.staticTexts["John Newton · 3/4 · 73 BPM"], 15, "the edit shows on the chart")
        shoot("editor-2-saved")
        try waitForServer(session, "the edited tempo") { $0.tempos.values.contains(73) }
        Thread.sleep(forTimeInterval: 3)  // a second song would have followed in the same round
        let after = try remote(session)
        XCTAssertEqual(after.songs.values.sorted(), ["Evening Hymn"], "the open editor's Save made another church song")
        XCTAssertEqual(after.tempos.values.sorted(), [73], "the edit did not reach the one song")
    }

    /// A chart opened from This Sunday reads the lineup's version of the song: a starter hymn's chart, opened while the hymn's first
    /// save is on its way, stays after the answer gives the hymn the church song's id.
    func testAChartOpenedFromThisSundayKeepsShowingAfterTheHymnsFirstSave() throws {
        let id = "lineup-sunday-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = try token(id, name: "Anna Visser")
        try hold("\(Self.firstSave) until-released")
        add("add-all-hail", titled: "All Hail the Power", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        try waitUntilHeld(Self.firstSave, "the hymn's first save")
        app.navigationBars.buttons.firstMatch.tap()
        let row = element(app, "song-all-hail")
        wait(row, 15, "This Sunday lists the hymn")
        row.tap()
        wait(app.buttons["Key, G"], 15, "the hymn's chart opens")
        XCTAssertTrue(try remote(session).songs.isEmpty, "the chart opened after the first save reached the server")

        try hold("")
        try waitForServer(session, "the hymn's first save") { $0.songs.values.contains("All Hail the Power of Jesus' Name") }
        let blank = app.staticTexts["Song not found"].appears(within: 5)
        shoot("sunday-chart-after-first-save")
        XCTAssertFalse(blank, "the chart went blank when the first save's answer gave the hymn the church song's id")
        XCTAssertTrue(app.buttons["Key, G"].exists, "the chart lost its dock")
    }

    // MARK: A refresh slower than the pull

    /// The sync a pull to refresh runs, held long enough that the list has finished its bounce and rests on the spinner.
    private static let slowRefresh = "GET /churches/[^/]+/changes 4"

    /// Owns task PLS-862's goal: "After a pull to refresh of any length, the Library list springs back to its resting place as soon as
    /// the refresh ends, with no empty band above its title." The sync the pull runs is held 4 seconds by the proxy; the Library shown is
    /// taller than the screen, as only such a list kept the band.
    func testTheLibraryComesBackToItsTopWhenASlowRefreshEnds() throws {
        let id = "lineup-pull-\(UUID().uuidString.prefix(8))"
        _ = try churchMadeAhead(id)
        let app = leaderOnTheLibrary(id)
        // The Songbook is the library long enough to scroll, which the slow refresh's band needs.
        XCTAssertTrue(app.openLibrary("Starter", timeout: 30), "the Library offers the Songbook")
        let chips = app.buttons["A to Z"].firstMatch
        wait(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'song-'")).firstMatch, 30, "the Library lists the starter songs")
        var rest = chips.frame.minY
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.5)
            if chips.frame.minY == rest { break }
            rest = chips.frame.minY
        }
        shoot("library-pull-1-at-rest")

        try hold(Self.slowRefresh)
        let list = app.scrollViews.containing(NSPredicate(format: "label == 'A to Z'")).firstMatch
        // Over the songs, not the A to Z control, which takes a touch for itself.
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).press(
            forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        // The drag returns only once the app idles, which the pull's refresh holds off until the 4-second hold ends, so a real pull's sync is
        // already listed here. The short wait keeps the foreground sync, which asks again every 30 seconds, from standing in for a missed pull.
        try waitUntilHeld("GET /churches/[^/]+/changes", "the pull's sync", timeout: 2)
        // The refresh has ended; the list is back at its top within 5 seconds.
        let back = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in chips.frame.minY == rest }, object: nil)
        let settled = XCTWaiter().wait(for: [back], timeout: 5)
        shoot("library-pull-2-after-the-refresh")
        XCTAssertTrue(settled == .completed, "the Library stayed \(chips.frame.minY - rest) points below its top after the refresh ended")
    }

    // MARK: A question during a set

    private static let songSave = "PUT /churches/[^/]+/songs/[^/]+$"
    private static let hymn: [String: Any] = [
        "title": "Evening Hymn", "writers": "John Newton", "copyright": "Public domain", "key": "G", "tempo": 72, "timeSignature": "3/4",
        "chordpro": "{title: Evening Hymn}\n{key: G}\n\n{start_of_verse: Verse 1}\nA[G]bide with [G7]me\n{end_of_verse}",
    ]

    /// A leader on This Sunday, whose one song they have just edited: the proxy holds that save, and a teammate's newer version of the song,
    /// with another title, is on the server already. Released, the save brings the question about the two versions.
    private func leaderWhoseSaveMeetsATeammates(_ id: String) throws -> XCUIApplication {
        deleteAccount(id)
        let session = try token(id, name: "Anna Visser")
        func made(_ path: String, _ body: [String: Any]) throws -> [String: Any] {
            try XCTUnwrap(try requests.change("POST", path, token: session, body: body) as? [String: Any], "the server's answer to \(path) is no object")
        }
        try requests.change("PATCH", "me", token: session, body: ["ageConfirmed16": true])
        let church =
            "churches/"
            + (try XCTUnwrap(
                try made("churches", ["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"])["id"] as? String))
        let song = try made("\(church)/songs", Self.hymn)
        let songID = try XCTUnwrap(song["id"] as? String)
        let teams = try XCTUnwrap(try requests.change("GET", "\(church)/teams", token: session) as? [[String: Any]])
        let sunday = try made(
            "\(church)/sundays",
            ["teamID": try XCTUnwrap(teams.first?["id"] as? String), "serviceAt": ISO8601DateFormatter().string(from: .now.addingTimeInterval(3 * 86_400))])
        let date = "\(church)/sundays/" + (try XCTUnwrap(sunday["id"] as? String))
        try requests.change("PUT", "\(date)/songs", token: session, body: ["songs": [["songID": songID, "key": "G"]]])
        try requests.change("POST", "\(date)/publish", token: session)

        let app = launch(id, reset: true)
        wait(app.buttons["welcome-sign-in"], 30, "a fresh app opens on Welcome")
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        let row = element(app, "song-\(songID.uppercased())")
        wait(row, 30, "signing in opens This Sunday with the hymn")
        // The first sync goes on after the row shows, and an answer that redraws the page during a tap takes the tap away.
        app.waitUntilIdle()

        try hold("\(Self.songSave) until-released")
        row.tap()
        wait(app.buttons["Edit chart"], 15, "the hymn's chart opens")
        app.openTextEditor()
        raiseTheTempoAndSave(app)
        try waitUntilHeld(Self.songSave, "the edited song's save")
        // Past the proxy, which would hold it too.
        let direct = LineupServer(address: try XCTUnwrap(env["PL_SYNC_SERVER"].flatMap(URL.init), "PL_SYNC_SERVER is not set; with_local_server.sh sets it"))
        let theirs = Self.hymn.merging(["title": Self.theirTitle, "baseVersion": try XCTUnwrap(song["version"] as? Int)]) { $1 }
        try direct.change("PUT", "\(church)/songs/\(songID)", token: session, body: theirs)
        if !isPad { app.navigationBars.buttons.firstMatch.tap() }
        wait(app.buttons["Start stage mode"], 15, "This Sunday offers stage mode")
        return app
    }
    private static let theirTitle = "Evening Hymn for choir"

    private func question(_ app: XCUIApplication) -> XCUIElement { app.alerts["Evening Hymn changed on the server"] }

    /// A question and stage mode's cover exist before they have come up whole, so the picture kept is the first that the next one matches.
    private func shootAtRest(_ name: String) {
        var last = Data()
        for _ in 0..<20 {
            let now = XCUIScreen.main.screenshot().pngRepresentation
            if now == last { break }
            last = now
        }
        shoot(name)
    }

    /// Ends the set the way a person does, then answers the question, which has to come up by itself.
    private func endTheSetAndAnswer(_ app: XCUIApplication, _ picture: String) {
        app.buttons["Hold to exit"].press(forDuration: 1.3)
        let asked = question(app).appears(within: 10)
        shootAtRest("\(picture)-asked-after-the-set")
        XCTAssertTrue(asked, "the set ended, and the question it held back was not asked")
        app.buttons["Keep theirs"].tap()
        XCTAssertTrue(question(app).waitForNonExistence(timeout: 10), "an answered question stayed on the screen")
        XCTAssertFalse(question(app).appears(within: 2), "an answered question was asked again")
        shootAtRest("\(picture)-answered")
    }

    /// Intent (issue #1591): the question about a song a teammate changed waits while a set plays, and is asked once the set ends.
    func testAQuestionThatComesDuringASetIsAskedAfterIt() throws {
        let app = try leaderWhoseSaveMeetsATeammates("lineup-question-\(UUID().uuidString.prefix(8))")
        app.buttons["Start stage mode"].tap()
        let stage = app.otherElements["stage-mode"]
        wait(stage.buttons["Hold to exit"], 10, "stage mode opens")
        shootAtRest("question-during-1-set-plays")

        try hold("")
        // The answer to the save puts the teammate's song on the stage, so the question has come up by the time its title shows.
        let closed = question(app).appears(within: 5)
        shootAtRest("question-during-2-question-came")
        XCTAssertFalse(closed, "the question closed stage mode during the set")
        wait(stage.staticTexts[Self.theirTitle], 15, "the teammate's version did not reach the set")
        XCTAssertFalse(question(app).appears(within: 3), "the question came up over the set")
        XCTAssertTrue(stage.buttons["Hold to exit"].isHittable, "the set does not play on")
        endTheSetAndAnswer(app, "question-during-3")
    }

    /// The same intent, for a set a widget starts while the question is on the screen: it opens, and the question comes back after it.
    func testAQuestionASetIsStartedOverIsAskedAgainAfterIt() throws {
        let app = try leaderWhoseSaveMeetsATeammates("lineup-question-over-\(UUID().uuidString.prefix(8))")
        try hold("")
        wait(question(app), 30, "the save's refusal asks whose version to keep")
        shootAtRest("question-over-1-asked")
        // The widget is on the Home Screen, so the person leaves the app first.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended, "the app is still in front")
        try openStageModesLink()
        expectTheSetOverTheQuestion(app, "question-over")
    }

    /// The same intent, for a set a link starts while the question is still fading in (issue #1689).
    func testASetStartedWhileAQuestionFadesInShows() throws {
        let app = try leaderWhoseSaveMeetsATeammates("lineup-question-fades-\(UUID().uuidString.prefix(8))")
        try withSlowAnimations {
            try hold("")
            wait(question(app), 30, "the save's refusal asks whose version to keep")
            try openStageModesLink()
        }
        expectTheSetOverTheQuestion(app, "question-fades")
    }

    private func expectTheSetOverTheQuestion(_ app: XCUIApplication, _ picture: String) {
        let leave = app.otherElements["stage-mode"].buttons["Hold to exit"]
        wait(leave, 15, "the link did not open stage mode over the question")
        shootAtRest("\(picture)-2-set-plays")
        XCTAssertFalse(question(app).appears(within: 3), "the question shows over the set")
        XCTAssertTrue(leave.isHittable, "the set does not play on")
        endTheSetAndAnswer(app, "\(picture)-3")
    }

    // MARK: A song brought back after a teammate removed it

    /// Intent: "After Bring mine back on a song a teammate archived, the open song page shows the person's version that came back, not the
    /// removed song." The teammate archives the song while the leader has a change in Edit chart that is not saved, so Save closes Edit chart
    /// and asks over the page.
    func testBringMineBackTurnsTheOpenPageToTheSongThatCameBack() throws {
        let id = "lineup-back-\(UUID().uuidString.prefix(8))"
        let (session, church) = try churchMadeAhead(id)
        let songs = "churches/\(church)/songs"
        let made = try XCTUnwrap(requests.change("POST", songs, token: session, body: Self.hymn) as? [String: Any])
        let song = try XCTUnwrap(made["id"] as? String)
        let app = leaderOnTheLibrary(id)
        let row = songRows(app, titled: "Evening Hymn").firstMatch
        wait(row, 30, "the Library lists the hymn")
        row.tap()
        wait(app.buttons["song-edit"], 15, "the hymn's chart opens")
        app.buttons["song-edit"].tap()
        wait(app.buttons["For everyone"], 5, "the leader is offered the team's chart")
        app.buttons["For everyone"].tap()
        let chord = app.staticTexts["chord G7"].firstMatch
        wait(chord, 5, "the chart shows the chord G7")
        chord.tap()
        wait(app.buttons["Change chord"], 5, "the chord's menu opens")
        app.buttons["Change chord"].tap()
        // Typed, since the picker's buttons are only the chords the song already has.
        let field = app.textFields["Any chord, like Dsus4"]
        wait(field, 5, "the chord picker opens")
        XCTAssertTrue(app.standsAboveKeys(field, within: 5), "the picker did not come to rest above the keyboard")
        field.tap()
        app.type("A", into: field)
        app.buttons["Use"].tap()
        wait(app.staticTexts["chord A"].firstMatch, 5, "the chord did not change")

        let archived = made.merging(["baseVersion": try XCTUnwrap(made["version"] as? Int), "archived": true]) { $1 }
        try requests.change("PUT", "\(songs)/\(song)", token: session, body: archived)
        // Coming back to the app reads the server at once, not up to 30 seconds later.
        XCUIDevice.shared.press(.home)
        app.activate()
        let told = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "This song was removed while you were editing.")).firstMatch
        wait(told, 30, "Edit chart says the song was removed")
        app.buttons["Save"].firstMatch.tap()
        let back = app.buttons["Bring mine back"]
        wait(back, 10, "the question says the song was removed")
        shootAtRest("back-1-the-question")
        back.tap()
        func shows(_ chord: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "chord \(chord) ")).firstMatch }
        let turned = shows("A").appears(within: 10)
        shootAtRest("back-2-the-page")
        XCTAssertTrue(turned, "the page did not turn to the song that came back")
        XCTAssertFalse(shows("G7").exists, "the page still shows the removed song")
        try waitForServer(session, "one new song with the change, and the removed song as it was") { _ in
            let held = try XCTUnwrap(requests.change("GET", songs, token: session) as? [[String: Any]])
            func charts(removed: Bool) -> [String] { held.filter { ($0["id"] as? String == song) == removed }.compactMap { $0["chordpro"] as? String } }
            return charts(removed: true).map { $0.contains("[G7]me") } == [true] && charts(removed: false).map { $0.contains("[A]me") } == [true]
        }
    }
}
