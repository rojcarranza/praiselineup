import XCTest

/// Intent (task PREB-14, the captain's words: "do the integration for" the frontend and the backend, on plan PREB-4): the app on two simulators against the test server, end to end. A leader on
/// one creates a church, builds and publishes a lineup and turns on notifications; a member on the other joins by the
/// invite link, sees the lineup, marks it ready, posts and turns on notifications; the leader sees the ready mark and the
/// post and posts an announcement; the member sees the announcement and the push banner. Since PLS-7 a prayer request is a
/// post, with no Pray button ("No Pray button and no expiry anywhere").
///
/// Each phase is one `xcodebuild test-without-building` run on its own simulator: A and C on the leader's, B and D on the
/// member's, and D starts before C and waits for it. `TEST_RUNNER_PL_JOURNEY_PHASE` picks the phase; without it every
/// phase is skipped. `TEST_RUNNER_PL_JOURNEY_DIR` is a folder on the Mac the phases share for the invite and the hand-over
/// markers, `TEST_RUNNER_PL_JOURNEY_RUN` tags this run's test accounts, `TEST_RUNNER_PL_SHOTS_DIR` keeps the pictures, and
/// phase E deletes the two accounts.
///
/// The local server has no APNs key, so it sends no push. C saves the push the server would send the member for the
/// announcement, `announcement-push.json` in that folder, and the nightly delivers it to the member's simulator with
/// `xcrun simctl push` once C has posted (issue #166). Apple's own delivery is `PushDeliveryUITests`, run on request.
final class TwoDeviceJourney: UITestCase {
    private let env = ProcessInfo.processInfo.environment
    /// The local server this journey runs against (`ios/Tools/with_local_server.sh`), never the shared test server.
    private var server: URL { URL(string: env["PL_JOURNEY_SERVER"] ?? "http://127.0.0.1:1")! }
    private var dir: URL { URL(fileURLWithPath: env["PL_JOURNEY_DIR"] ?? "") }
    private var run: String { env["PL_JOURNEY_RUN"] ?? "run" }
    private var leaderID: String { "journey-leader-\(run)" }
    private var memberID: String { "journey-member-\(run)" }
    private let leaderName = "Anna Visser"
    private let memberName = "Daniel Bakker"
    private let request = "Please pray for my exam on Thursday."
    private let announcement = "Rehearsal moves to 7 pm this Thursday."
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func phase(_ letter: String) throws {
        continueAfterFailure = false
        try XCTSkipUnless(env["PL_JOURNEY_PHASE"] == letter, "phase \(letter) runs with TEST_RUNNER_PL_JOURNEY_PHASE=\(letter)")
        try XCTSkipIf(env["PL_JOURNEY_DIR"] == nil, "the phases share TEST_RUNNER_PL_JOURNEY_DIR")
        try XCTSkipIf(env["PL_JOURNEY_SERVER"] == nil, "the phases run against the local server named by TEST_RUNNER_PL_JOURNEY_SERVER")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    // MARK: Phases

    /// A, the leader's device: create the church, build and publish a two-song lineup, turn notifications on.
    func testPhaseALeaderCreatesTheChurchPublishesTheLineupAndTurnsOnNotifications() throws {
        try phase("A")
        let app = launch(leaderID, name: leaderName, reset: true)
        keepRoot("leader")
        wait(app.staticTexts["Your songs, in your key, ready to play."], 10, "a fresh app opens on Welcome")
        app.buttons["Get started"].tap()
        app.buttons["choice-church"].tap()
        wait(app.staticTexts["Create a church"], 20, "signing in leads to Create a church")
        for (field, text) in [("church-name", "New Life Church"), ("church-country", "Netherlands")] {
            let f = app.textFields[field]
            f.tap()
            if let old = f.value as? String, !old.isEmpty, old != field { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            f.typeText(text)
        }
        app.staticTexts["Create a church"].tap()
        app.buttons["I am 16 or older"].tap()
        app.buttons["Sign in and create"].tap()
        app.chooseSignIn()
        wait(app.staticTexts["Invite your team"], 20, "a new church shows its invite")
        // The label spells the code out for VoiceOver ("W T W 4 4 N"); the field shows it as WTW-44N.
        let label = app.staticTexts["invite-code-value"].label
        let plain = label.replacingOccurrences(of: "Invite code ", with: "").filter { $0.isLetter || $0.isNumber }
        XCTAssertEqual(plain.count, 6, "the invite shows the server's code: \(label)")
        try save(
            Shared(
                code: String(plain.prefix(3)) + "-" + String(plain.dropFirst(3)),
                link: server.appendingPathComponent("join").appendingPathComponent(plain).absoluteString))
        shoot("a1-leader-invite")
        app.buttons["Done"].tap()
        wait(app.navigationBars["This Sunday"], 10, "creating a church lands on This Sunday")
        wait(app.buttons["Build setlist"], 10, "a new church has no lineup yet")
        shoot("a2-leader-sunday-no-lineup")
        app.buttons["Build setlist"].tap()
        wait(app.buttons["Add from library"], 10, "the lineup editor opens")
        for _ in 0..<2 {
            app.buttons["Add from library"].tap()
            let add = first(app, idPrefix: "add-")
            wait(add, 10, "the library offers the church's starter songs")
            add.tap()
        }
        wait(app.staticTexts["Songs · 2"], 5, "two songs are in the lineup")
        let publish = app.buttons["Publish and notify the team"]
        if !publish.isHittable { app.swipeUp() }
        publish.tap()
        wait(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Published to your church'")).firstMatch, 5, "the lineup is published")
        shoot("a3-leader-published")
        app.navigationBars.buttons.firstMatch.tap()
        wait(app.staticTexts["Setlist · 2 songs"], 10, "This Sunday shows the published lineup")
        shoot("a4-leader-sunday-lineup")
        app.terminate()

        // Opened again without the reset, the session stays in the data root; the leader turns notifications on.
        keepSignedIn(leaderID, name: leaderName)
        let again = launch(leaderID, name: leaderName, reset: false, route: "notifications")
        allowNotifications(again, picture: "a5-leader-notifications-on")
    }

    /// B, the member's device: join by the invite link, see the lineup, mark both songs ready, post, turn notifications on.
    func testPhaseBMemberJoinsByLinkSeesTheLineupMarksReadyPostsAndTurnsOnNotifications() throws {
        try phase("B")
        let shared = try loadShared()
        let app = launch(memberID, name: memberName, reset: true, extra: ["-plOpenLink", shared.link])
        keepRoot("member")
        // The app reads the link before its first frame and first run opens on Join, so Welcome never shows (issue #157).
        wait(app.staticTexts["Join with a code"], 20, "a fresh app given the invite link opens on Join")
        XCTAssertEqual(app.textFields["invite-code"].value as? String, shared.code, "the link's code is in the field")
        shoot("b1-member-join-by-link")
        app.buttons["I am 16 or older"].tap()
        app.buttons["Sign in and join"].tap()
        app.chooseSignIn()
        wait(app.navigationBars["This Sunday"], 20, "joining lands on This Sunday")
        let lineup = app.staticTexts["Setlist · 2 songs"]
        wait(lineup, 45, "the leader's published lineup arrives from the server")
        shoot("b2-member-sunday-synced")
        // The rows' ids are read before any song opens: the open song's dock is also "song-" prefixed on the iPad.
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'song-' AND identifier != 'song-dock'")).allElementsBoundByIndex
        let ids = rows.map(\.identifier)
        XCTAssertEqual(ids.count, 2, "the lineup has two song rows")
        // Mark ready sits under the chart's last page, and the library's first songs are long hymns of several pages, so the
        // pages are turned until it shows, as a person would.
        let mark = app.buttons["Mark ready"]
        let page = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart page'")).firstMatch
        for (i, id) in ids.enumerated() {
            app.descendants(matching: .any)[id].firstMatch.tap()
            var turns = 0
            while !mark.appears(within: 2), turns < 8 {
                if page.exists { page.swipeLeft() }
                turns += 1
            }
            wait(mark, 5, "the song opens with Mark ready under its last page")
            mark.tap()
            wait(app.buttons["Ready"], 5, "the song is marked ready")
            if i == 0 { shoot("b3-member-ready") }
            if !lineup.isHittable { app.navigationBars.buttons.firstMatch.tap() }  // the iPhone pushed the song; the iPad shows it beside
        }
        wait(app.staticTexts["You're ready for Sunday"], 5, "both songs are marked ready")
        shoot("b4-member-ready-for-sunday")
        app.terminate()

        keepSignedIn(memberID, name: memberName)
        let team = launch(memberID, name: memberName, reset: false, route: "team")
        wait(team.buttons["New post"], 20, "the Team feed opens")
        team.buttons["New post"].tap()
        let text = team.textViews["post-text"].exists ? team.textViews["post-text"] : team.textFields["post-text"]
        XCTAssertTrue(team.standsAboveKeys(text, within: 5), "the new post sheet opens with the keyboard")
        text.tap()
        text.typeText(request)
        team.buttons["Post to Sunday band"].tap()
        wait(team.staticTexts[request], 5, "the post is in the feed")
        shoot("b5-member-post")
        team.terminate()

        let settings = launch(memberID, name: memberName, reset: false, route: "notifications")
        XCTAssertFalse(settings.staticTexts["Your songs, in your key, ready to play."].appears(within: 5), "the app remembers the member's session")
        allowNotifications(settings, picture: "b6-member-notifications-on")
    }

    /// C, the leader's device again: the member's ready mark and post arrived; once the member's device is on its feed
    /// (phase D), the leader posts an announcement.
    func testPhaseCLeaderSeesTheReadyMarkAndThePostAndPostsAnAnnouncement() throws {
        try phase("C")
        try resumeRoot("leader")
        let app = launch(leaderID, name: leaderName, reset: false)
        XCTAssertFalse(app.staticTexts["Your songs, in your key, ready to play."].appears(within: 5), "the app remembers the leader's session")
        wait(app.staticTexts["1 of 2 teammates ready"], 60, "the member's ready marks reach the leader")
        shoot("c1-leader-teammate-ready")
        app.terminate()

        let team = launch(leaderID, name: leaderName, reset: false, route: "team")
        wait(team.staticTexts[request], 60, "the member's post reaches the leader's feed")
        shoot("c2-leader-sees-the-post")
        XCTAssertTrue(waitForMark("member-waiting", 180), "the member's device is on its feed before the announcement goes out")
        team.buttons["New post"].tap()
        XCTAssertTrue(team.standsAboveKeys(team.buttons["Announcement"], within: 5), "the leader may post an announcement")
        team.buttons["Announcement"].tap()
        let text = team.textViews["post-text"].exists ? team.textViews["post-text"] : team.textFields["post-text"]
        text.tap()
        text.typeText(announcement)
        team.buttons["Post to Sunday band"].tap()
        wait(team.staticTexts[announcement], 5, "the announcement is in the feed")
        shoot("c3-leader-announcement")
        try saveAnnouncementPush()
        mark("leader-posted")
    }

    /// D, the member's device, started before C: on the feed, the announcement and its push banner arrive while the app is open.
    /// The push makes the open app fetch the feed; without one, its next fetch of the feed comes after this wait.
    func testPhaseDMemberSeesTheAnnouncementAndThePushBanner() throws {
        try phase("D")
        try resumeRoot("member")
        let app = launch(memberID, name: memberName, reset: false, route: "team")
        XCTAssertFalse(app.staticTexts["Your songs, in your key, ready to play."].appears(within: 5), "the app remembers the member's session")
        wait(app.staticTexts[request], 20, "the member's own post is in the feed")
        mark("member-waiting")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "announcement in Sunday band")).firstMatch
        let posted = app.staticTexts[announcement]
        var bannerSeen = false
        let deadline = Date().addingTimeInterval(300)
        while Date() < deadline {
            if !bannerSeen, banner.exists {
                bannerSeen = true
                shoot("d1-member-push-banner")
            }
            if bannerSeen, posted.exists { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        shoot("d2-member-feed-updated")
        XCTAssertTrue(posted.exists, "the leader's announcement reached the member's feed")
        XCTAssertTrue(bannerSeen, "the announcement arrived as a push banner while the app was open")
        mark("member-done")
    }

    /// E, any device: the two test accounts are deleted (the member first, since the leader is the church's last admin).
    func testPhaseEDeletesTheTestAccounts() throws {
        try phase("E")
        let member = signInThroughAPI(memberID, name: memberName)
        XCTAssertEqual(api("DELETE", "me", token: member.token).0, 204, "the member's test account is deleted")
        let leader = signInThroughAPI(leaderID, name: leaderName)
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204, "the leader's test account is deleted")
    }

    // MARK: Driving the app

    private func launch(_ id: String, name: String, reset: Bool, route: String? = nil, extra: [String] = []) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                server: server,
                arguments: [
                    "-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", id, "-plTestName", name, "-showStarterSongs", "1",
                ] + (route.map { ["-plRoute", $0] } ?? []) + extra, freshRoot: reset))
        return app
    }

    /// Opened once without the reset, the test sign-in from Welcome puts the session in the data root, so later launches
    /// follow their route; a sign-in from Welcome lands on This Sunday whatever the route says. It signs in with Welcome's
    /// "I already have an account", which opens no keyboard: Join focuses its code field, and a tap made while the keyboard
    /// slides in goes to the keyboard's window, so Join's sign-in button sometimes never ran (issue #145).
    private func keepSignedIn(_ id: String, name: String) {
        let app = launch(id, name: name, reset: false)
        let returning = app.buttons["welcome-sign-in"]
        if returning.appears(within: 4) {
            returning.tap()
            app.chooseSignIn()
        }
        wait(app.navigationBars["This Sunday"], 20, "the kept session opens on This Sunday")
        app.terminate()
    }

    /// How long the system may take to ask about notifications. On a simulator just booted from a clone, SpringBoard
    /// starts its notification service late and asks only then, later the busier the Mac: issue #145 measured it 26
    /// seconds after boot on a quiet Mac and up to 276 on a busy one, and in ten runs of phase A on a busy Mac the
    /// question came more than 10 seconds after the tap four times, at most 239.
    private let systemQuestionWait: TimeInterval = 600

    /// Turns notifications on from the Notifications screen and answers the system's question with Allow.
    private func allowNotifications(_ app: XCUIApplication, picture: String) {
        let access = app.descendants(matching: .any)["notifications-access"].firstMatch
        wait(access, 20, "the Notifications screen shows the access row")
        // The row offers to turn them on until the app has read that they are allowed already.
        if !app.staticTexts["Notifications are on"].appears(within: 1) {
            access.tap()
            let allow = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Allow'")).firstMatch
            wait(allow, systemQuestionWait, "the system asks about notifications")
            XCTAssertTrue(allow.answersQuestion(within: 10), "the system takes Allow for an answer")
        }
        wait(app.staticTexts["Notifications are on"], 10, "notifications are on for this device")
        shoot(picture)
    }

    private func first(_ app: XCUIApplication, idPrefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", idPrefix)).firstMatch
    }

    private func wait(_ element: XCUIElement, _ timeout: TimeInterval, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.appears(within: timeout), message, file: file, line: line)
    }

    /// The whole screen, banners included, into `TEST_RUNNER_PL_SHOTS_DIR`.
    private func shoot(_ name: String) {
        guard let dir = env["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    // MARK: What the phases share

    private struct Shared: Codable {
        var code: String
        var link: String
    }
    private var sharedFile: URL { dir.appendingPathComponent("journey.json") }
    private func save(_ shared: Shared) throws { try JSONEncoder().encode(shared).write(to: sharedFile) }
    private func loadShared() throws -> Shared { try JSONDecoder().decode(Shared.self, from: Data(contentsOf: sharedFile)) }
    /// Phases A and C run on one simulator and B and D on another, each as its own test run, so a run's data root is handed on in a file:
    /// C and D open the root their role's first phase made, with the session and store it saved, as main's launches without a reset did.
    private func keepRoot(_ role: String) {
        try? dataRoot.write(to: dir.appendingPathComponent("root-\(role)"), atomically: true, encoding: .utf8)
    }
    private func resumeRoot(_ role: String) throws {
        resumeDataRoot(try String(contentsOf: dir.appendingPathComponent("root-\(role)"), encoding: .utf8))
    }
    private func mark(_ name: String) { FileManager.default.createFile(atPath: dir.appendingPathComponent(name).path, contents: nil) }

    private func waitForMark(_ name: String, _ timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        return false
    }

    // MARK: The server, for the cleanup

    private struct Session { var token: String }

    private func api(_ method: String, _ path: String, token: String? = nil, body: [String: Any]? = nil) -> (Int, Any?) {
        var request = URLRequest(url: URL(string: path, relativeTo: server)!, timeoutInterval: 20)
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

    private func signInThroughAPI(_ id: String, name: String) -> Session {
        let json = api("POST", "auth/test", body: ["appleUserID": id, "displayName": name]).1 as? [String: Any]
        return Session(token: json?["token"] as? String ?? "")
    }

    /// Saves the push the server sends the member for the leader's announcement: the server's own payload for a new post
    /// (`kind` post, `postKind` announcement, the alert "New announcement in <team>"), with the team and post ids this run's
    /// server gave them. The app reads `kind` and `postKind` to decide whether to show it, and fetches either way.
    /// The app shows a new post at once and sends it in a sync round after a short pause for more edits (`SyncEngine.editPause`),
    /// so the server is asked until it holds the announcement, as the member's device waits for it.
    private func saveAnnouncementPush() throws {
        let leader = signInThroughAPI(leaderID, name: leaderName)
        let churches = api("GET", "churches", token: leader.token).1 as? [[String: Any]] ?? []
        let church = try XCTUnwrap(churches.first?["id"] as? String, "the leader's church is on the server")
        let deadline = Date().addingTimeInterval(30)
        repeat {
            if let push = announcementPush(church: church, token: leader.token) {
                try JSONSerialization.data(withJSONObject: push).write(to: dir.appendingPathComponent("announcement-push.json"))
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        } while Date() < deadline
        XCTFail("the server holds the leader's announcement within 30 seconds of posting")
    }

    private func announcementPush(church: String, token: String) -> [String: Any]? {
        let teams = api("GET", "churches/\(church)/teams", token: token).1 as? [[String: Any]] ?? []
        for team in teams {
            guard let teamID = team["id"] as? String, let teamName = team["name"] as? String else { continue }
            let posts = api("GET", "churches/\(church)/teams/\(teamID)/posts", token: token).1 as? [[String: Any]] ?? []
            guard let post = posts.first(where: { $0["kind"] as? String == "announcement" && $0["body"] as? String == announcement }),
                let postID = post["id"] as? String
            else { continue }
            return [
                "aps": ["alert": ["body": "New announcement in \(teamName)"], "sound": "default", "thread-id": teamID],
                "kind": "post", "postKind": "announcement", "teamID": teamID, "postID": postID,
            ]
        }
        return nil
    }
}
