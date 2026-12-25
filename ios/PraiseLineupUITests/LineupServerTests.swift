import XCTest

/// Intent (issue #1328): when a wait in `LineupServerGroupUITests` fails, its message says whether the test's own sign-in or a read
/// failed, with the status code or error, and which church songs, setlists and lineup the server held; a failed sign-in or read stops
/// the test at once under its own name. These tests need no app and no server: each makes one fault in the answers `LineupServer` gets.
final class LineupServerTests: UITestCase {
    /// The paths asked of the server, in order.
    private var asked: [String] = []

    /// A server with one church of one song and one setlist, whose answer to a `METHOD path` in `faults` is that one instead.
    private func server(songs: String? = nil, sundays: String? = nil, faults: [String: LineupServer.Answer] = [:]) -> LineupServer {
        let answers = [
            "POST auth/test": #"{"token":"t"}"#,
            "GET me": "{}",
            "GET churches": #"[{"id":"c"}]"#,
            "GET churches/c/songs": songs ?? #"[{"id":"s","title":"Evening Hymn","tempo":72}]"#,
            "GET churches/c/sundays": sundays
                ?? #"[{"id":"d","serviceAt":"2027-01-03T09:00:00Z","scriptNote":"Pray first","songs":[{"id":"l","songID":"s","tempo":90}]}]"#,
        ]
        return LineupServer(address: URL(string: "http://server.invalid")!) { [self] request in
            let key = "\(request.httpMethod ?? "") \((request.url?.path ?? "").dropFirst())"
            asked.append(key)
            return faults[key] ?? LineupServer.Answer(status: answers[key] == nil ? 404 : 200, body: answers[key]?.data(using: .utf8))
        }
    }

    private func message(_ run: () throws -> Void, file: StaticString = #filePath, line: UInt = #line) -> String {
        var message = ""
        XCTAssertThrowsError(try run(), file: file, line: line) { message = $0.localizedDescription }
        return message
    }

    func testARefusedSignInIsNamedWithItsStatus() {
        let server = server(faults: ["POST auth/test": .init(status: 500)])
        XCTAssertEqual(message { _ = try server.signIn("a", name: "Anna") }, "the test's own sign-in failed: POST auth/test: status 500")
    }

    func testASignInWithNoTokenInItsAnswerIsNamed() {
        let server = server(faults: ["POST auth/test": .init(status: 200, body: Data("{}".utf8))])
        XCTAssertEqual(message { _ = try server.signIn("a", name: "Anna") }, "the test's own sign-in failed: the answer has no token")
    }

    /// A real dropped connection, through URLSession: nothing listens on port 1.
    func testASignInThatGetsNoAnswerIsNamedWithItsError() {
        let server = LineupServer(address: URL(string: "http://127.0.0.1:1")!)
        let message = message { _ = try server.signIn("a", name: "Anna") }
        XCTAssertTrue(message.hasPrefix("the test's own sign-in failed: POST auth/test: error \""), message)
        XCTAssertTrue(message.hasSuffix("\", status 0"), message)
    }

    func testAReadThatFailsEndsTheWaitAtOnceUnderItsOwnName() {
        let reads = ["me", "churches", "churches/c/songs", "churches/c/sundays"]
        for path in reads {
            asked = []
            let server = server(faults: ["GET \(path)": .init(status: 401)])
            XCTAssertEqual(
                message { try server.wait("t", "the hymn", timeout: 60) { _ in false } }, "the test's read failed: GET \(path): status 401")
            XCTAssertEqual(asked.last, "GET \(path)", "the wait went on after a failed read")
            XCTAssertEqual(asked.filter { $0 == "GET \(path)" }.count, 1, "the wait polled again after a failed read")
        }
    }

    func testAReadThatGetsNoAnswerIsNamedWithItsError() {
        let server = server(faults: ["GET churches/c/songs": .init(error: URLError(.timedOut))])
        let message = message { _ = try server.holdings("t") }
        XCTAssertTrue(message.hasPrefix("the test's read failed: GET churches/c/songs: error \""), message)
        XCTAssertTrue(message.hasSuffix("\", status 0"), message)
    }

    func testAnAnswerThatIsNotTheExpectedListIsNamed() {
        let server = server(songs: "{}")
        XCTAssertEqual(message { _ = try server.holdings("t") }, "the test's read failed: GET churches/c/songs: the answer is not the expected JSON")
    }

    /// A read the wait's own condition makes, as for this person's settings on a song.
    func testAFailedReadInTheWaitsConditionEndsTheWait() {
        let server = server(faults: ["GET churches/c/songs/s/prefs": .init(status: 503)])
        XCTAssertEqual(
            message { try server.wait("t", "the setting") { _ in try server.readObject("churches/c/songs/s/prefs", token: "t").isEmpty } },
            "the test's read failed: GET churches/c/songs/s/prefs: status 503")
    }

    func testAWaitThatRunsOutNamesTheSongsSetlistsAndLineupTheServerHeld() {
        let server = server()
        XCTAssertEqual(
            message { try server.wait("t", "the edited tempo", timeout: 0) { _ in false } },
            #"the server never had the edited tempo; it holds church songs: ["Evening Hymn (72 BPM)"]; "#
                + #"setlists: ["2027-01-03T09:00:00Z not published [\"Evening Hymn\"] note \"Pray first\""]; lineup: ["Evening Hymn (90 BPM)"]"#)
    }

    /// The server refused the song's save, so the setlist is there without it.
    func testAWaitThatRunsOutShowsASongTheServerNeverStored() {
        let server = server(songs: "[]", sundays: #"[{"id":"d","serviceAt":"2027-01-03T09:00:00Z","songs":[]}]"#)
        XCTAssertEqual(
            message { try server.wait("t", "the hymn's first save", timeout: 0) { _ in false } },
            #"the server never had the hymn's first save; it holds church songs: []; setlists: ["2027-01-03T09:00:00Z not published []"]; lineup: []"#)
    }
}
