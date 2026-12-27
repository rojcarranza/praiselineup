// `PushDeliveryUITests` runs on request (`PL_PUSH_SERVER`): a member on a simulator receives each kind from Apple's
// sandbox with the app closed.

import XCTest

/// Intent (captain's goal, PREB-24): "a phone receives lineup, rota and post notifications" through Apple, with the app closed.
/// A real send: the server named by PL_PUSH_SERVER (TEST_RUNNER_PL_PUSH_SERVER to xcodebuild) needs Apple's key, and a simulator
/// on this Mac takes real pushes from Apple's sandbox. Skipped without it, so it runs on request and never on an ordinary test run.
/// Makes two test accounts and deletes them again.
final class PushDeliveryUITests: UITestCase {
    private var server: URL!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        let address = ProcessInfo.processInfo.environment["PL_PUSH_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PL_PUSH_SERVER is not set; this journey only runs on request")
        server = URL(string: address)
    }

    // MARK: The leader, through the API

    private struct Session {
        var token: String
        var userID: String
    }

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

    private func signIn(_ id: String, name: String) -> Session {
        let json = api("POST", "auth/test", body: ["appleUserID": id, "displayName": name]).1 as? [String: Any]
        let user = json?["user"] as? [String: Any]
        return Session(token: json?["token"] as? String ?? "", userID: user?["id"] as? String ?? "")
    }

    // MARK: The phone

    /// With `TEST_RUNNER_PL_SHOTS_DIR` set, keeps a picture of the screen for the change's evidence.
    private func shoot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Waits for Apple's banner on the home screen, naming what arrived.
    private func expectBanner(_ words: String, picture: String, file: StaticString = #filePath, line: UInt = #line) {
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(banner.appears(within: 60), "no notification saying \"\(words)\" arrived", file: file, line: line)
        shoot(picture)
        banner.swipeUp()
    }

    func testAMemberWithTheAppClosedReceivesEachKindAndNotAMutedOne() throws {
        let leaderID = "push-lead-\(UUID().uuidString.prefix(8))"
        let memberID = "push-member-\(UUID().uuidString.prefix(8))"
        let leader = signIn(leaderID, name: "Anna Visser")
        addTeardownBlock { [self] in api("DELETE", "me", token: leader.token) }
        api("PATCH", "me", token: leader.token, body: ["ageConfirmed16": true])
        let church =
            api("POST", "churches", token: leader.token, body: ["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"]).1
            as? [String: Any]
        let churchID = church?["id"] as? String ?? ""
        let teams = api("GET", "churches/\(churchID)/teams", token: leader.token).1 as? [[String: Any]]
        let teamID = teams?.first?["id"] as? String ?? ""
        let invite = api("POST", "churches/\(churchID)/invites", token: leader.token, body: ["teamID": teamID]).1 as? [String: Any]
        let code = invite?["code"] as? String ?? ""
        XCTAssertEqual(code.count, 6)

        // The member joins on this phone and allows notifications.
        let app = launch(
            LaunchScenario(
                server: server,
                arguments: [
                    "-plRoute", "notifications", "-myPart", "Chords", "-smallestTextSize", "14", "-mutedNotificationKinds", "()",
                    "-plTestSignIn", memberID, "-plTestName", "Daniel Bakker",
                ], freshRoot: true))
        addTeardownBlock { [self] in
            let member = signIn(memberID, name: "Daniel Bakker")
            api("DELETE", "me", token: member.token)
        }
        app.buttons["I have an invite code"].tap()
        let field = app.textFields["invite-code"]
        field.tap()
        field.typeText(code.lowercased())
        app.buttons["I am 16 or older"].tap()
        app.buttons["Sign in and join"].tap()
        app.chooseSignIn()
        let access = app.descendants(matching: .any)["notifications-access"]
        XCTAssertTrue(access.appears(within: 30), "joining opens the notification settings this launch names")
        let on = app.staticTexts["Notifications are on"]
        if !on.appears(within: 3) {  // a simulator that already allowed them is not asked twice
            access.tap()
            // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
            let allow = springboard.buttons["Allow"].firstMatch
            XCTAssertTrue(allow.appears(within: 90), "the system did not ask for permission")  // a just-made simulator takes its time
            XCTAssertTrue(allow.answersQuestion(within: 10), "the system takes Allow for an answer")
        }
        XCTAssertTrue(on.appears(within: 15))
        Thread.sleep(forTimeInterval: 10)  // the token goes to the server in the background
        shoot("push-allowed")
        let member = signIn(memberID, name: "Daniel Bakker")

        // With the app closed, each kind arrives from Apple.
        XCUIDevice.shared.press(.home)
        let posts = "churches/\(churchID)/teams/\(teamID)/posts"
        api("POST", posts, token: leader.token, body: ["kind": "announcement", "body": "Run-through at 9:15"])
        expectBanner("New announcement in Sunday band", picture: "push-announcement")
        // PLS-7: a devotion, a prayer request or anything else is a post.
        api("POST", posts, token: leader.token, body: ["kind": "post", "body": "Please pray for my mum"])
        expectBanner("New post in Sunday band", picture: "push-post")

        let sunday =
            api(
                "POST", "churches/\(churchID)/sundays", token: leader.token,
                body: ["teamID": teamID, "serviceAt": ISO8601DateFormatter().string(from: Date().addingTimeInterval(3 * 86400)), "title": "Harvest Sunday"]
            ).1 as? [String: Any]
        let sundayPath = "churches/\(churchID)/sundays/\(sunday?["id"] as? String ?? "")"
        api("PUT", "\(sundayPath)/roles", token: leader.token, body: ["roles": [["userID": member.userID, "roleName": "Keys"]]])
        api("POST", "\(sundayPath)/publish", token: leader.token)
        expectBanner("Setlist published for Sunday band", picture: "push-lineup")
        api("PUT", "\(sundayPath)/roles", token: leader.token, body: ["roles": [["userID": member.userID, "roleName": "Drums"]]])
        expectBanner("Rota changed for Sunday band", picture: "push-rota")

        // Mute announcements on the phone: Apple is not asked to send one, and a team post still comes.
        app.activate()
        let announcements = app.switches["Announcements"]
        XCTAssertTrue(announcements.appears(within: 15))
        announcements.tap()
        Thread.sleep(forTimeInterval: 5)  // the muted kinds go to the server in the background
        XCUIDevice.shared.press(.home)
        api("POST", posts, token: leader.token, body: ["kind": "announcement", "body": "Muted on this phone"])
        api("POST", posts, token: leader.token, body: ["kind": "post", "body": "Not muted"])
        let muted = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'New announcement in Sunday band'")).firstMatch
        expectBanner("New post in Sunday band", picture: "push-after-mute")
        XCTAssertFalse(muted.exists, "a muted announcement arrived")
    }
}
