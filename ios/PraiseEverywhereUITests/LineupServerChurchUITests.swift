import XCTest

/// Intent (task PREB-27's goal): "After a leader in a church on the server adds a starter hymn in the lineup editor, its row stays
/// visible and editable once the sync has run." A real leader against a real server, named by PE_LINEUP_SERVER
/// (TEST_RUNNER_PE_LINEUP_SERVER to xcodebuild); skipped without it, so it runs on request. The two slow-connection tests also need
/// ios/Tools/slow_proxy.py in front of that server and its rules file named by PE_SLOW_RULES. Each test makes one test account and
/// deletes it again.
final class LineupServerChurchUITests: XCTestCase {
    private var server: URL!
    private let env = ProcessInfo.processInfo.environment

    override func setUpWithError() throws {
        continueAfterFailure = false
        let address = env["PE_LINEUP_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PE_LINEUP_SERVER is not set; this journey only runs on request")
        server = URL(string: address)
    }

    // MARK: The server's own answer

    @discardableResult
    private func api(_ method: String, _ path: String, token: String? = nil, body: Any? = nil) -> (Int, Any?) {
        var request = URLRequest(url: URL(string: path, relativeTo: server)!, timeoutInterval: 30)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let done = DispatchSemaphore(value: 0)
        var out: (Int, Any?) = (0, nil)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            out = ((response as? HTTPURLResponse)?.statusCode ?? 0, data.flatMap { try? JSONSerialization.jsonObject(with: $0) })
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    private func token(_ id: String, name: String) -> String {
        (api("POST", "auth/test", body: ["appleUserID": id, "displayName": name]).1 as? [String: Any])?["token"] as? String ?? ""
    }

    /// The church this leader made, its songs by id and this Sunday's lineup as the server keeps it.
    private struct Remote {
        var songs: [String: String] = [:]
        var lineup: [(id: String, songID: String, title: String, tempo: Int?)] = []
        var published = false
    }

    private func remote(_ token: String) -> Remote {
        var out = Remote()
        let me = api("GET", "me", token: token).1 as? [String: Any]
        let churches = (me?["churches"] as? [[String: Any]]) ?? (api("GET", "churches", token: token).1 as? [[String: Any]]) ?? []
        guard let church = (churches.first?["id"] as? String) ?? ((churches.first?["church"] as? [String: Any])?["id"] as? String) else { return out }
        for song in (api("GET", "churches/\(church)/songs", token: token).1 as? [[String: Any]]) ?? [] {
            if let id = song["id"] as? String, let title = song["title"] as? String { out.songs[id] = title }
        }
        guard let sunday = ((api("GET", "churches/\(church)/sundays", token: token).1 as? [[String: Any]]) ?? []).first else { return out }
        out.published = sunday["publishedAt"] is String
        let lines = ((sunday["songs"] as? [[String: Any]]) ?? []).sorted { ($0["position"] as? Int ?? 0) < ($1["position"] as? Int ?? 0) }
        out.lineup = lines.map { line in
            let id = line["songID"] as? String ?? ""
            return (line["id"] as? String ?? "", id, out.songs[id] ?? "unknown song \(id)", line["tempo"] as? Int)
        }
        return out
    }

    private func waitForServer(_ token: String, _ what: String, timeout: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line,
                               until: (Remote) -> Bool) {
        let end = Date.now.addingTimeInterval(timeout)
        var last = Remote()
        while Date.now < end {
            last = remote(token)
            if until(last) { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("the server never had \(what); it has \(last.lineup.map(\.title))", file: file, line: line)
    }

    // MARK: The phone

    private func shoot(_ name: String) {
        guard let dir = env["PE_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func launch(_ id: String, reset: Bool, route: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-myPart", "Chords", "-smallestTextSize", "14", "-peTestSignIn", id, "-peTestName", "Anna Visser", "-peServer", server.absoluteString]
            + (reset ? ["-peResetStore"] : []) + (route.map { ["-peRoute", $0] } ?? [])
        app.launch()
        return app
    }

    private func wait(_ element: XCUIElement, _ timeout: TimeInterval, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message, file: file, line: line)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// A leader with a new church on the server, on the lineup editor with no songs yet.
    private func leaderOnTheEditor(_ id: String) -> XCUIApplication {
        let app = launch(id, reset: true)
        wait(app.staticTexts["Practise this Sunday's lineup, together."], 30, "a fresh app opens on Welcome")
        app.buttons["Create a church instead"].tap()
        wait(app.staticTexts["Create a church"], 30, "signing in leads to Create a church")
        for (name, text) in [("church-name", "Riverside Church"), ("church-country", "Netherlands")] {
            let f = app.textFields[name]
            f.tap()
            if let old = f.value as? String, !old.isEmpty, old != name { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            f.typeText(text)
        }
        app.staticTexts["Create a church"].tap()
        app.buttons["I am 16 or older"].tap()
        app.buttons["Create church"].tap()
        wait(app.staticTexts["Invite your team"], 30, "a new church shows its invite")
        app.buttons["Done"].tap()
        wait(app.buttons["Build lineup"], 30, "a new church has no lineup yet")
        app.buttons["Build lineup"].tap()
        wait(app.buttons["Add from library"], 15, "the lineup editor opens")
        return app
    }

    private func add(_ id: String, _ app: XCUIApplication) {
        app.buttons["Add from library"].tap()
        let row = element(app, id)
        wait(row, 15, "the library offers \(id)")
        row.tap()
    }

    /// The row's id names the song. A starter hymn's row id becomes the church song's server id once the sync has run.
    private func rowWithServerID(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier MATCHES 'lineup-[0-9A-Fa-f-]{36}'")).firstMatch
    }

    /// Holds requests matching `rule` for the rest of this test. Holds stay under the app's 20-second timeout, which would end the
    /// request instead of slowing it.
    private func hold(_ rule: String) throws {
        let file = try XCTUnwrap(env["PE_SLOW_RULES"])
        try rule.write(toFile: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? "".write(toFile: file, atomically: true, encoding: .utf8) }
    }

    private func deleteAccount(_ id: String) {
        addTeardownBlock { [self] in api("DELETE", "me", token: token(id, name: "Anna Visser")) }
    }

    // MARK: The journey

    func testAStarterHymnKeepsItsRowThroughEverySyncAndStaysEditable() {
        let id = "lineup-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = token(id, name: "Anna Visser")

        // Add a starter hymn: its row shows at once, under its bundled id.
        add("add-grace", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        shoot("1-just-added")

        // The sync runs: the hymn is a church song on the server and the row now carries that song's id.
        waitForServer(session, "Amazing Grace as a church song in the lineup") { $0.lineup.map(\.title) == ["Amazing Grace"] }
        let row = rowWithServerID(app)
        wait(row, 30, "the row did not take the church song's id; before PREB-27's fix it disappeared here")
        XCTAssertEqual(row.identifier, "lineup-\(remote(session).lineup[0].songID.uppercased())", "the row is the server's church song")
        XCTAssertTrue(app.buttons["Remove Amazing Grace"].exists, "the row's controls are there")
        XCTAssertTrue(app.staticTexts["Amazing Grace"].isHittable, "the row is on screen")
        shoot("2-after-first-sync")

        // A later round pulls the server's copy over the store: the 30-second loop.
        Thread.sleep(forTimeInterval: 35)
        XCTAssertTrue(app.staticTexts["Songs · 1"].exists && app.staticTexts["Amazing Grace"].isHittable, "a later pull took the row away")
        shoot("3-after-a-later-pull")

        // Editable: this Sunday's tempo, two steps up from its own 72, reaches the server under the church song's id.
        row.tap()
        wait(app.buttons["Save for this Sunday"], 15, "the song's sheet did not open")
        app.buttons["Increase"].tap()
        app.buttons["Increase"].tap()
        shoot("4-editing-after-sync")
        app.buttons["Save for this Sunday"].tap()
        wait(app.staticTexts["74 BPM"], 10, "the row did not show this Sunday's tempo")
        waitForServer(session, "this Sunday's tempo 74") { $0.lineup.first?.tempo == 74 }
        XCTAssertTrue(app.staticTexts["74 BPM"].exists, "the tempo went away after the sync")

        // A second starter hymn into a Sunday the server already knows, moved above the first.
        add("add-holy", app)
        wait(app.staticTexts["Songs · 2"], 10, "the second song is counted")
        waitForServer(session, "both songs") { $0.lineup.count == 2 }
        wait(app.buttons["Move Holy, Holy, Holy up"], 10, "the second song's row is there")
        app.buttons["Move Holy, Holy, Holy up"].tap()
        waitForServer(session, "the new order") { $0.lineup.map(\.title) == ["Holy, Holy, Holy", "Amazing Grace"] }
        XCTAssertTrue(app.staticTexts["Holy, Holy, Holy"].frame.minY < app.staticTexts["Amazing Grace"].frame.minY, "the rows follow the server's order")
        shoot("5-two-songs-reordered")

        // Remove and add back: the hymn is now a church song and is offered under its server id.
        app.buttons["Remove Amazing Grace"].tap()
        wait(app.staticTexts["Songs · 1"], 10, "the song came out")
        waitForServer(session, "one song") { $0.lineup.map(\.title) == ["Holy, Holy, Holy"] }
        app.buttons["Add from library"].tap()
        let offered = app.descendants(matching: .any).matching(NSPredicate(format: "identifier MATCHES 'add-[0-9A-Fa-f-]{36}'")).firstMatch
        wait(offered, 15, "the church's copy of the hymn is offered")
        offered.tap()
        wait(app.staticTexts["Songs · 2"], 10, "the song came back")
        waitForServer(session, "both songs again") { $0.lineup.map(\.title) == ["Holy, Holy, Holy", "Amazing Grace"] }
        XCTAssertEqual(Set(remote(session).songs.values), ["Holy, Holy, Holy", "Amazing Grace"], "no duplicate church song was made")

        // Publish; the rows stay through the sync that follows.
        let publish = app.buttons["Publish and notify the team"]
        if !publish.isHittable { app.swipeUp() }
        publish.tap()
        wait(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Published to your church'")).firstMatch, 10, "the lineup is published")
        waitForServer(session, "the published lineup") { $0.published }
        Thread.sleep(forTimeInterval: 3)
        for _ in 0..<3 where !app.staticTexts["Songs · 2"].isHittable { app.swipeDown() }
        XCTAssertTrue(app.staticTexts["Holy, Holy, Holy"].exists && app.staticTexts["Amazing Grace"].exists, "publishing took a row away")
        shoot("6-published-after-sync")

        // Reopened from This Sunday, the rows are there.
        app.navigationBars.buttons.firstMatch.tap()
        wait(app.staticTexts["Lineup · 2 songs"], 15, "This Sunday shows the lineup")
        shoot("7-this-sunday")
        let edit = app.buttons["Edit lineup"]
        wait(edit, 10, "This Sunday offers Edit lineup")
        edit.tap()
        wait(app.buttons["Remove Amazing Grace"], 15, "the reopened editor shows the hymn's row")
        XCTAssertTrue(app.buttons["Remove Holy, Holy, Holy"].exists, "the reopened editor shows the other row")
        shoot("8-reopened")
        app.terminate()

        // Closed and opened again without the reset: the saved copy still has the rows.
        let again = launch(id, reset: false)
        let signIn = again.buttons["Sign in with Apple"]
        if signIn.waitForExistence(timeout: 6) { signIn.tap() }
        wait(again.navigationBars["This Sunday"], 30, "the kept session opens on This Sunday")
        again.terminate()
        let editor = launch(id, reset: false, route: "lineup-editor")
        wait(editor.buttons["Remove Amazing Grace"], 30, "after a relaunch the editor shows the hymn's row")
        XCTAssertTrue(editor.buttons["Remove Holy, Holy, Holy"].exists)
        XCTAssertTrue(editor.staticTexts["Songs · 2"].exists)
        shoot("9-relaunched")
    }

    /// A slow connection: the proxy holds the song's first save while the leader opens the row, so the sheet is open when the sync
    /// renames the hymn.
    func testTheSheetOpenWhenTheSyncRenamesTheHymnStaysEditable() throws {
        try XCTSkipIf(env["PE_SLOW_RULES"] == nil, "needs the slow proxy")
        let id = "lineup-sheet-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = token(id, name: "Anna Visser")
        try hold("POST /churches/[^/]+/songs$ 17")
        add("add-grace", app)
        let row = element(app, "lineup-grace")
        wait(row, 10, "the row is there before the sync")
        row.tap()
        wait(app.buttons["Save for this Sunday"], 15, "the song's sheet opens")
        XCTAssertTrue(remote(session).lineup.isEmpty, "the sheet opened before the hymn's first save reached the server")
        app.buttons["Increase"].tap()
        shoot("sheet-1-open-before-rename")
        waitForServer(session, "the church song in the lineup") { $0.lineup.map(\.title) == ["Amazing Grace"] }
        let lineupSong = remote(session).lineup[0].id
        Thread.sleep(forTimeInterval: 2)
        shoot("sheet-2-open-after-rename")
        XCTAssertTrue(app.buttons["Save for this Sunday"].exists, "the open sheet emptied when the sync renamed the hymn")
        app.buttons["Increase"].tap()
        shoot("sheet-3-edited-after-rename")
        app.buttons["Save for this Sunday"].tap()
        wait(app.staticTexts["74 BPM"], 10, "the edit made across the rename was lost")
        waitForServer(session, "this Sunday's tempo 74") { $0.lineup.first?.tempo == 74 }
        XCTAssertEqual(remote(session).lineup.first?.id, lineupSong, "the song keeps its place in the lineup, which ready marks name")
        XCTAssertTrue(app.buttons["Remove Amazing Grace"].exists, "the row is there after the save")
        shoot("sheet-4-saved")
    }

    /// A slow connection: the proxy holds the lineup's save while the leader adds a second hymn. The row added during that save stays.
    func testAHymnAddedWhileTheLineupIsBeingSavedKeepsItsRow() throws {
        try XCTSkipIf(env["PE_SLOW_RULES"] == nil, "needs the slow proxy")
        let id = "lineup-add-\(UUID().uuidString.prefix(8))"
        deleteAccount(id)
        let app = leaderOnTheEditor(id)
        let session = token(id, name: "Anna Visser")
        try hold("PUT /churches/[^/]+/sundays/[^/]+/songs$ 17")
        add("add-grace", app)
        wait(app.staticTexts["Songs · 1"], 10, "the song is counted")
        // The hymn has become a church song, so the lineup's save is on its way and being held.
        wait(rowWithServerID(app), 30, "the row takes the church song's id")
        add("add-holy", app)
        wait(app.staticTexts["Songs · 2"], 10, "the second song is counted")
        XCTAssertTrue(remote(session).lineup.isEmpty, "the second hymn went in before the first save reached the server")
        shoot("add-1-second-hymn-during-save")
        // The held save answers and the round's pull follows; that pull is what could take the new row away.
        Thread.sleep(forTimeInterval: 20)
        shoot("add-2-after-first-save")
        XCTAssertTrue(app.staticTexts["Songs · 2"].exists, "the hymn added during the save went away")
        XCTAssertTrue(app.buttons["Remove Holy, Holy, Holy"].exists, "the hymn added during the save has no row")
        waitForServer(session, "both songs") { $0.lineup.map(\.title) == ["Amazing Grace", "Holy, Holy, Holy"] }
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(app.staticTexts["Songs · 2"].exists && app.buttons["Remove Holy, Holy, Holy"].exists, "the rows stay after the second save's pull")
        shoot("add-3-after-sync")
    }
}
