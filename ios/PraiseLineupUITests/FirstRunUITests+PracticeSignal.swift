import Network
import XCTest

/// Intent (PLS-751 part 1, measure practice): each practice start sends one anonymous signal carrying only the tool, the kind of group
/// and a bucket of days to the person's next date, with no song title, name or id; signed out, nothing leaves the phone. The app's
/// signals go to a listener in this test (`-plAnalyticsEcho`, Debug builds only) instead of TelemetryDeck, so the test reads the request
/// bodies the app really sends. Runs with the rest of FirstRunUITests through ios/Tools/with_local_server.sh.
extension FirstRunUITests {
    func testEachPracticeStartSendsTheToolTheGroupKindAndTheDaysToTheNextDate() throws {
        let listener = try SignalListener()
        let id = "ui-practice-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(id, name: "Anna Visser")
        defer { _ = api("DELETE", "me", token: leader.token) }
        _ = api("PATCH", "me", token: leader.token, body: ["ageConfirmed16": true])
        let (_, band) = api(
            "POST", "churches", token: leader.token,
            body: ["name": "The Wanderers", "country": "Netherlands", "firstTeamName": "The Wanderers", "kind": "band"])
        let bandID = try XCTUnwrap(band?["id"] as? String, "the server made no band")
        let teams = apiList("churches/\(bandID)/teams", token: leader.token)
        let teamID = try XCTUnwrap(teams.first?["id"] as? String, "the band has no team")
        // Two calendar days from today, in the evening: the bucket is 2-3 at any hour the test runs.
        let calendar = Calendar.current
        let gig = calendar.date(byAdding: .hour, value: 19, to: calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: .now))!)!
        let (_, date) = api(
            "POST", "churches/\(bandID)/sundays", token: leader.token, body: ["teamID": teamID, "serviceAt": ISO8601DateFormatter().string(from: gig)])
        let dateID = try XCTUnwrap(date?["id"] as? String, "the server made no date")
        XCTAssertEqual(api("POST", "churches/\(bandID)/sundays/\(dateID)/publish", token: leader.token).0, 200)
        // The band's own song, its chords in time (x_beats), so its click can carry the backing band.
        XCTAssertEqual(
            api(
                "POST", "churches/\(bandID)/songs", token: leader.token,
                body: [
                    "title": "Evening Hymn", "artist": "John Newton", "writers": "John Newton", "copyright": "Public domain", "key": "G", "tempo": 72,
                    "timeSignature": "3/4",
                    "chordpro":
                        "{title: Evening Hymn}\n{key: G}\n\n{start_of_verse}\nA[G]bide with [G7]me, fast [C]falls the [G]eventide\n{x_beats: 3 3 3 3}\n{end_of_verse}",
                ]
            ).0, 200, "the server takes the band's song")

        let app = launch(id, name: "Anna Visser", extra: ["-plAnalyticsEcho", listener.address, "-plSilentAudio", "-showStarterSongs", "1"])
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.section("Tools").waitForExistence(timeout: 30), "signing in opens the band")
        // Screens opened along the way send their own signals; only practice starts are read below.
        let practice = { listener.bodies.filter { $0.contains("PraiseLineup.practiceStarted") } }

        app.section("Tools").tap()
        app.buttons["Start click"].tap()
        XCTAssertTrue(wait { practice().count == 1 }, "the Tools metronome sent no practice signal")
        app.buttons["Stop click"].tap()

        app.section("Library").tap()
        let hymn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Evening Hymn'")).firstMatch
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Title, artist or key'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15), "the Library has a search")
        search.tap()
        search.typeText("Evening Hymn")
        XCTAssertTrue(hymn.waitForExistence(timeout: 30), "the Library lists the band's song")
        hymn.tap()
        XCTAssertTrue(app.buttons["Click"].waitForExistence(timeout: 10), "the song page opened")
        app.buttons["Click"].tap()
        // The Sound button sits on the click's bar, which shows while the click plays and hides 3 seconds after the last touch, so it is
        // tapped at once; turning the band on does not restart the click.
        app.buttons["Sound"].tap()
        XCTAssertTrue(wait { practice().count == 2 }, "the song page click sent no practice signal")
        let bandSwitch = app.switches["band-switch"]
        XCTAssertTrue(bandSwitch.waitForExistence(timeout: 10), "the Sound sheet offers the band")
        bandSwitch.tap()
        app.buttons["Close"].tap()
        stopSongClick(app)
        XCTAssertEqual(practice().count, 2, "changing the sound counted as a practice start")
        app.buttons["Click"].tap()
        XCTAssertTrue(wait { practice().count == 3 }, "the backing band sent no practice signal")
        stopSongClick(app)

        app.section("Tools").tap()
        app.buttons["Tuner"].tap()
        XCTAssertTrue(wait { practice().count == 4 }, "the tuner sent no practice signal")

        let sent = try practice().map(Self.entry)
        XCTAssertEqual(
            sent.map { $0.payload },
            [
                ["tool": "metronome", "group": "band", "nextDate": "2-3"],
                ["tool": "songClick", "group": "band", "nextDate": "2-3"],
                ["tool": "backingBand", "group": "band", "nextDate": "2-3"],
                ["tool": "tuner", "group": "band", "nextDate": "2-3"],
            ])
        for body in listener.bodies {
            for secret in ["Evening Hymn", "The Wanderers", "Anna Visser", id, bandID, teamID, dateID, leader.userID] {
                XCTAssertFalse(body.localizedCaseInsensitiveContains(secret), "a signal carries \(secret)")
            }
        }
        XCTAssertTrue(sent.allSatisfy { $0.user.count == 64 }, "the person is not a hashed number")
        listener.keep(as: "practice-signals-band")
    }

    func testAJustMePlayerWhoNeverSignedInSendsNothing() throws {
        let listener = try SignalListener()
        let app = launch("ui-justme-\(UUID().uuidString.prefix(8))", name: "Ruth Jansen", extra: ["-plAnalyticsEcho", listener.address, "-plSilentAudio"])
        app.buttons["Get started"].tap()
        app.buttons["choice-just-me"].tap()
        app.buttons["instrument-skip"].tap()
        XCTAssertTrue(app.navigationBars["Practice"].waitForExistence(timeout: 10), "Just me opens Practice")
        app.section("Tools").tap()
        app.buttons["Start click"].tap()
        XCTAssertTrue(app.buttons["Stop click"].waitForExistence(timeout: 5), "the click started")
        app.buttons["Stop click"].tap()
        app.buttons["Tuner"].tap()
        // The click and the tuner sent before this line if they sent at all: a signal leaves at once, on a background task.
        XCTAssertFalse(wait(timeout: 5) { !listener.bodies.isEmpty }, "a signed-out Just me player sent \(listener.bodies)")
        listener.keep(as: "practice-signals-just-me")
    }

    /// Stops the song page's click with its dock button alone: while the click plays the button reads "Click, <tempo>", and a tap stops
    /// the click when the bar shows or brings the bar back when it has hidden. A tap on the bar's own Stop button could land on the
    /// chart if the bar hid between finding the button and the tap.
    private func stopSongClick(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let stopped = app.buttons["Click"]
        let playing = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click, '")).firstMatch
        for _ in 0..<4 where !stopped.exists {
            if playing.exists { playing.tap() }
            _ = stopped.waitForExistence(timeout: 1.5)
        }
        XCTAssertTrue(stopped.exists, "the song page's click did not stop", file: file, line: line)
    }

    private func apiList(_ path: String, token: String) -> [[String: Any]] {
        var request = URLRequest(
            url: URL(string: path, relativeTo: URL(string: ProcessInfo.processInfo.environment["PL_FIRSTRUN_SERVER"]!)!)!, timeoutInterval: 30)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let done = DispatchSemaphore(value: 0)
        var out: [[String: Any]] = []
        URLSession.shared.dataTask(with: request) { data, _, _ in
            out = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    private func wait(timeout: TimeInterval = 10, until condition: @escaping () -> Bool) -> Bool {
        let met = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [met], timeout: timeout) == .completed
    }

    private static func entry(_ body: String) throws -> (payload: [String: String], user: String) {
        let list = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(body.utf8)) as? [[String: Any]])
        let entry = try XCTUnwrap(list.first)
        return (try XCTUnwrap(entry["payload"] as? [String: String]), entry["clientUser"] as? String ?? "")
    }
}

/// An HTTP listener on this machine's loopback address that keeps every request body and answers 200, standing in for TelemetryDeck's intake.
/// The simulator shares the Mac's network, so the app reaches the test runner's port.
final class SignalListener: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var received: [String] = []
    private(set) var address = ""

    init() throws {
        // Bound to the loopback address only, so no other device on the Mac's network can reach it.
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global())
            self?.read(connection, Data())
        }
        listener.start(queue: .global())
        guard ready.wait(timeout: .now() + 10) == .success, let port = listener.port else { throw ListenerFailed() }
        address = "http://127.0.0.1:\(port.rawValue)/v2/"
    }

    /// Thrown, not skipped: a test whose listener never started has checked nothing and must fail.
    struct ListenerFailed: Error {}

    deinit { listener.cancel() }

    var bodies: [String] { lock.withLock { received } }

    /// Reads until the headers and the Content-Length body are in, then keeps the body.
    private func read(_ connection: NWConnection, _ sofar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, done, error in
            guard let self else { return }
            let all = sofar + (data ?? Data())
            if let split = all.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: all[..<split.lowerBound], as: UTF8.self)
                let length =
                    head.split(separator: "\r\n").first { $0.lowercased().hasPrefix("content-length:") }
                    .flatMap { Int($0.split(separator: ":")[1].trimmingCharacters(in: .whitespaces)) } ?? 0
                let body = all[split.upperBound...]
                if body.count >= length {
                    lock.withLock { received.append(String(decoding: body.prefix(length), as: UTF8.self)) }
                    connection.send(
                        content: Data("HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8),
                        completion: .contentProcessed { _ in connection.cancel() })
                    return
                }
            }
            if done || error != nil {
                connection.cancel()
                return
            }
            read(connection, all)
        }
    }

    /// With `TEST_RUNNER_PL_SHOTS_DIR` set, keeps every body received as the change's evidence.
    func keep(as name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? bodies.joined(separator: "\n").write(toFile: "\(dir)/\(name).txt", atomically: true, encoding: .utf8)
    }
}
