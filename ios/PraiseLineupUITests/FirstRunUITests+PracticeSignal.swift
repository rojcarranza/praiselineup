import Network
import XCTest

/// Intent (PLS-751 part 1, measure practice): each practice start, looping a section and turning its tempo ladder on among them, sends one
/// anonymous signal carrying only the tool, the kind of group and a bucket of days to the person's next date, with no song title, name or
/// id; signed out, nothing leaves the phone. The app's signals go to a listener in this test (`-plAnalyticsEcho`, Debug builds only)
/// instead of TelemetryDeck, so the test reads the request bodies the app really sends. Runs with the rest of FirstRunUITests through
/// ios/Tools/with_local_server.sh.
///
/// Both tests open the Tuner, which counts its start and then asks for the microphone. They answer Don't Allow before they end, as
/// `TunerUITests` does, so no sound is taken from the Mac (issue #1052): a question left up was answered Allow by XCTest at the next
/// test's first tap, and every later Tuner of the run opened the Mac's microphone, which the simulator aborts on a Mac whose audio input
/// stalls (ios/README.md).
extension FirstRunUITests {
    func testEachPracticeStartSendsTheToolTheGroupKindAndTheDaysToTheNextDate() throws {
        startWithTheMicrophoneUndecided()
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
        // The band's own song, its chords in time (x_beats), so its click can carry the backing band and its verse can be looped. The band
        // stops the click at the song's end, so the song has 48 beats (40 s at 72 BPM) and still plays when Loop is pressed.
        XCTAssertEqual(
            api(
                "POST", "churches/\(bandID)/songs", token: leader.token,
                body: [
                    "title": "Evening Hymn", "artist": "John Newton", "writers": "John Newton", "copyright": "Public domain", "key": "G", "tempo": 72,
                    "timeSignature": "3/4",
                    "chordpro":
                        "{title: Evening Hymn}\n{key: G}\n\n{start_of_verse: Verse 1}\nA[G]bide with [G7]me, fast [C]falls the [G]eventide\n{x_beats: 3 3 3 3}\n"
                        + "The [Em]darkness [C]deepens, [D]Lord with [G]me abide\n{x_beats: 3 3 3 3}\n"
                        + "When [G]other helpers [D]fail and [Em]comforts [C]flee\n{x_beats: 3 3 3 3}\n"
                        + "Help [G]of the helpless, [D]O a[D7]bide with [G]me\n{x_beats: 3 3 3 3}\n{end_of_verse}",
                ]
            ).0, 200, "the server takes the band's song")

        let app = launch(
            id, name: "Anna Visser", extra: ["-plAnalyticsEcho", listener.address, "-plSilentAudio", "-showStarterSongs", "1"])
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        // `section` brings out an upright iPad's tucked sidebar only if the page beside it shows when it is called (issue #1052).
        XCTAssertTrue(app.navigationBars["Next gig"].appears(within: 30), "signing in opens the band")
        XCTAssertTrue(app.section("Tools").appears(within: 5), "the tabs, or an iPad's sidebar, offer Tools")
        // Screens opened along the way send their own signals; only practice starts are read below.
        let practice = { listener.bodies.filter { $0.contains("PraiseLineup.practiceStarted") } }

        app.section("Tools").tap()
        app.buttons["Start click"].tap()
        XCTAssertTrue(wait { practice().count == 1 }, "the Tools metronome sent no practice signal")
        app.buttons["Stop click"].tap()

        app.section("Library").tap()
        let hymn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Evening Hymn'")).firstMatch
        // A band of one group opens its Library on the band's own songs, with their own search.
        XCTAssertTrue(app.librarySearch.appears(within: 15), "the Library has a search")
        app.searchLibrary("Evening Hymn")
        XCTAssertTrue(hymn.appears(within: 30), "the Library lists the band's song")
        hymn.tap()
        XCTAssertTrue(app.buttons["Click"].appears(within: 10), "the song page opened")
        app.buttons["Click"].tap()
        // The Sound button sits on the click's bar, which shows while the click plays and hides 3 seconds after the last touch, so it is
        // tapped at once; turning the band on does not restart the click.
        app.buttons["Sound"].tap()
        XCTAssertTrue(wait { practice().count == 2 }, "the song page click sent no practice signal")
        let bandSwitch = app.switches["band-switch"]
        XCTAssertTrue(bandSwitch.appears(within: 10), "the Sound sheet offers the band")
        bandSwitch.tap()
        app.buttons["Close"].tap()
        // Leaving the song page stops its click, which the bar's own Stop button cannot do reliably once the bar hides; the band choice is
        // kept for the song, so the next start on it plays the band. An iPad has no way back from the song, which sits beside the Library:
        // it leaves by the sidebar, and the Library shows the same song on its return.
        if UIDevice.current.userInterfaceIdiom == .pad {
            app.section("Tools").tap()
            XCTAssertTrue(app.buttons["Tuner"].appears(within: 10), "the sidebar opened Tools")
            app.section("Library").tap()
        } else {
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(hymn.appears(within: 10), "the Library still lists the band's song")
            hymn.tap()
        }
        XCTAssertEqual(practice().count, 2, "changing the sound counted as a practice start")
        XCTAssertTrue(app.buttons["Click"].appears(within: 10), "the song page opened again with its click stopped")
        app.buttons["Click"].tap()
        XCTAssertTrue(wait { practice().count == 3 }, "the backing band sent no practice signal")

        let verse = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'chart-section-name' AND label CONTAINS 'Verse 1'"))
            .firstMatch
        XCTAssertTrue(verse.appears(within: 5), "the chart shows the verse's tag")
        verse.tap()
        let offer = app.descendants(matching: .any)["loop-offer"].firstMatch
        XCTAssertTrue(offer.appears(within: 3), "a tag tap while the band plays offered no loop")
        offer.tap()
        XCTAssertTrue(wait { practice().count == 4 }, "looping the verse sent no practice signal")
        // The panel grows in over the dock; a tap before it settles lands where its switch is not yet.
        let ladder = app.descendants(matching: .any)["loop-ladder"].firstMatch
        XCTAssertTrue(ladder.appears(within: 3), "the loop panel has no tempo ladder switch")
        // The panel settles in well under a second, but on a busy Mac one look at the screen can take XCTest over 3 s (issue #1052).
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: ladder)
        XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 10), .completed, "the loop panel's ladder switch never came into reach")
        ladder.tap()
        XCTAssertTrue(wait { practice().count == 5 }, "turning the tempo ladder on sent no practice signal")

        app.section("Tools").tap()
        app.buttons["Tuner"].tap()
        refuseTheMicrophone()
        XCTAssertTrue(wait { practice().count == 6 }, "the tuner sent no practice signal")

        let sent = try practice().map(Self.entry)
        XCTAssertEqual(
            sent.map { $0.payload },
            [
                ["tool": "metronome", "group": "band", "nextDate": "2-3"],
                ["tool": "songClick", "group": "band", "nextDate": "2-3"],
                ["tool": "backingBand", "group": "band", "nextDate": "2-3"],
                ["tool": "loop", "group": "band", "nextDate": "2-3"],
                ["tool": "ladder", "group": "band", "nextDate": "2-3"],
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
        startWithTheMicrophoneUndecided()
        let listener = try SignalListener()
        let app = launch("ui-justme-\(UUID().uuidString.prefix(8))", name: "Ruth Jansen", extra: ["-plAnalyticsEcho", listener.address, "-plSilentAudio"])
        app.buttons["Get started"].tap()
        app.buttons["choice-just-me"].tap()
        app.buttons["instrument-skip"].tap()
        XCTAssertTrue(app.navigationBars["Practice"].appears(within: 10), "Just me opens Practice")
        app.section("Tools").tap()
        app.buttons["Start click"].tap()
        XCTAssertTrue(app.buttons["Stop click"].appears(within: 5), "the click started")
        app.buttons["Stop click"].tap()
        app.buttons["Tuner"].tap()
        refuseTheMicrophone()
        // The click and the tuner sent before this line if they sent at all: a signal leaves at once, on a background task.
        XCTAssertFalse(wait(timeout: 5) { !listener.bodies.isEmpty }, "a signed-out Just me player sent \(listener.bodies)")
        listener.keep(as: "practice-signals-just-me")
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

    /// An earlier test of the run may have answered the question, and the Tuner asks only while it is undecided, so it is reset before the
    /// launch. The test leaves its own Don't Allow in place: a denied microphone never opens, and `TunerUITests` resets it for itself.
    private func startWithTheMicrophoneUndecided() {
        XCUIApplication().resetAuthorizationStatus(for: .microphone)
    }

    /// Fails rather than letting the Tuner open the Mac's microphone when the question does not come.
    private func refuseTheMicrophone() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(alert.appears(within: 5), "the Tuner asks for the microphone")
        // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
        let refuse = alert.buttons.matching(NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow"])).firstMatch
        XCTAssertTrue(refuse.answersQuestion(within: 10), "the microphone question is still up")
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

/// An HTTP listener on this machine's loopback address that keeps every request body and answers 200, standing in for TelemetryDeck's intake
/// or, given the words of its answer, for a server with that one answer.
/// The simulator shares the Mac's network, so the app reaches the test runner's port.
final class SignalListener: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var received: [String] = []
    private(set) var address = ""
    /// The body of every answer.
    private let answer: Data

    init(answer: String = "") throws {
        self.answer = Data(answer.utf8)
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
                        content: Data("HTTP/1.1 200 OK\r\nContent-Length: \(answer.count)\r\nConnection: close\r\n\r\n".utf8) + answer,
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
