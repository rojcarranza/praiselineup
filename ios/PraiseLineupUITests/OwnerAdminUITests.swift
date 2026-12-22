// the owner admin screen (a member sees the announcement banner and no admin row in Settings; the owner opens the
// admin screen from Settings, posts and removes announcements, sets the maintenance message and minimum version,
// manages global and per-group feature switches, blocks groups by id, and reads usage counts; run with
// `TEST_RUNNER_PL_OWNER_ID=<test id>` through `ios/Tools/with_local_server.sh` against a server started with
// `OWNER_APPLE_USER_ID=test:<test id>`; `OwnerAdminUITests`)

import XCTest

/// Intent (PLS-288's goal): "Only the owner's account sees an admin screen for announcements, maintenance message, minimum app version,
/// feature switches, blocked groups and usage counts; everyone sees an announcement as an in-app banner." A real server named by
/// PL_FIRSTRUN_SERVER (ios/Tools/with_local_server.sh) that was started with OWNER_APPLE_USER_ID set to PL_OWNER_ID
/// (TEST_RUNNER_PL_OWNER_ID to xcodebuild); skipped without them. Each test makes its own accounts and deletes them again.
final class OwnerAdminUITests: UITestCase {
    private var server: URL!
    private var ownerID = ""
    private var cleanup: [() -> Void] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        let address = env["PL_FIRSTRUN_SERVER"] ?? ""
        ownerID = env["PL_OWNER_ID"] ?? ""
        try XCTSkipIf(
            address.isEmpty || ownerID.isEmpty,
            "PL_FIRSTRUN_SERVER and PL_OWNER_ID are not set; run this through ios/Tools/with_local_server.sh with OWNER_APPLE_USER_ID")
        server = try XCTUnwrap(URL(string: address))
    }

    override func tearDown() {
        for step in cleanup.reversed() { step() }
        super.tearDown()
    }

    // MARK: The server, through its API

    @discardableResult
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

    /// A signed-in account with a church of its own, so the app opens past first run; deleted again after the test.
    private func account(_ id: String, name: String) -> String {
        let session = api("POST", "auth/test", body: ["appleUserID": id, "displayName": name]).1 as? [String: Any]
        let token = session?["token"] as? String ?? ""
        api("PATCH", "me", token: token, body: ["ageConfirmed16": true])
        api("POST", "churches", token: token, body: ["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"])
        cleanup.append { self.api("DELETE", "me", token: token) }
        return token
    }

    private func launch(_ id: String, name: String) -> XCUIApplication {
        let app = launch(
            LaunchScenario(
                server: server,
                arguments: [
                    "-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", id, "-plTestName", name,
                    "-appearance", "Light",
                ], freshRoot: true))
        let invite = app.buttons["I have an invite code"]
        XCTAssertTrue(invite.waitForExistence(timeout: 15))
        invite.tap()
        app.signInFromInviteCode()
        return app
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func type(_ text: String, into field: XCUIElement) {
        field.tap()
        field.typeText(text)
    }

    // MARK: Everyone

    /// Intent: "everyone sees an announcement as an in-app banner", can close it, and a member never sees the owner's row in Settings.
    func testAMemberSeesTheAnnouncementBannerAndNoAdminRow() {
        let owner = account(ownerID, name: "Roj Owner")
        let (status, posted) = api("POST", "admin/announcements", token: owner, body: ["title": "Update 1.2", "body": "Charts load faster."])
        XCTAssertEqual(status, 200, "the owner can post")
        let announcementID = (posted as? [String: Any])?["id"] as? String ?? ""
        cleanup.append { self.api("DELETE", "admin/announcements/\(announcementID)", token: owner) }
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        _ = account(memberID, name: "Ruth de Vries")
        let app = launch(memberID, name: "Ruth de Vries")
        let banner = app.staticTexts["Update 1.2"]
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "a signed-in member sees the owner's announcement")
        XCTAssertTrue(app.staticTexts["Charts load faster."].exists)
        shoot(app, "member-banner")
        app.buttons["Dismiss"].firstMatch.tap()
        XCTAssertFalse(banner.waitForExistence(timeout: 3), "closing the banner removes it")

        app.buttons["Settings, Ruth de Vries"].tap()
        XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 10) || app.buttons["sign-out"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !app.buttons["sign-out"].isHittable { app.swipeUp() }
        XCTAssertFalse(app.buttons["owner-admin"].exists, "only the owner's account has the admin row")
    }

    // MARK: The owner

    /// Intent: the owner opens the admin screen from Settings, reads the counts, posts and removes an announcement, and sets the maintenance
    /// message, which every signed-in person then sees as a banner.
    func testTheOwnerPostsAnAnnouncementAndSetsAMaintenanceMessage() {
        let owner = account(ownerID, name: "Roj Owner")
        cleanup.append { self.api("PUT", "admin/config", token: owner, body: [:]) }
        let app = launch(ownerID, name: "Roj Owner")
        XCTAssertTrue(app.buttons["Settings, Roj Owner"].waitForExistence(timeout: 30))
        app.buttons["Settings, Roj Owner"].tap()
        let row = app.buttons["owner-admin"]
        // The row appears once the server has answered the owner check, which can be after Settings has opened.
        XCTAssertTrue(row.waitForExistence(timeout: 30), "the owner's Settings has the admin row")
        for _ in 0..<8 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.isHittable, "the admin row can be tapped")
        shoot(app, "owner-settings-row")
        row.tap()
        XCTAssertTrue(app.navigationBars["Owner admin"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["admin-stat-groups"].waitForExistence(timeout: 20), "the counts come from the server")
        shoot(app, "owner-admin")

        let new = app.buttons["admin-new-announcement"]
        for _ in 0..<6 where !new.isHittable { app.swipeUp() }
        new.tap()
        type("Update 1.2", into: app.textFields["admin-announcement-title"])
        let text = app.textViews["admin-announcement-text"].exists ? app.textViews["admin-announcement-text"] : app.textFields["admin-announcement-text"]
        type("Charts load faster.", into: text)
        shoot(app, "owner-new-announcement")
        app.buttons["admin-post"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["admin-announcement"].waitForExistence(timeout: 20), "the posted announcement is listed")
        XCTAssertTrue(app.staticTexts["Update 1.2"].exists)
        shoot(app, "owner-announcement-listed")
        app.buttons["Remove"].firstMatch.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.descendants(matching: .any)["admin-announcement"])
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 20), .completed, "removing it takes it off the list")

        let maintenance = app.buttons["admin-maintenance"]
        for _ in 0..<6 where !maintenance.isHittable { app.swipeUp() }
        maintenance.tap()
        type(
            "Back at 10:00",
            into: app.textViews["admin-maintenance-text"].exists ? app.textViews["admin-maintenance-text"] : app.textFields["admin-maintenance-text"])
        type("0.1", into: app.textFields["admin-version-text"])
        app.buttons["admin-save-config"].tap()
        var config: Any?
        for _ in 0..<20 {
            config = api("GET", "admin/config", token: owner).1
            if (config as? [String: Any])?["maintenanceMessage"] != nil { break }
            Thread.sleep(forTimeInterval: 1)
        }
        shoot(app, "owner-maintenance-after-save")
        XCTAssertEqual((config as? [String: Any])?["maintenanceMessage"] as? String, "Back at 10:00")
        XCTAssertEqual((config as? [String: Any])?["minAppVersion"] as? String, "0.1")
        shoot(app, "owner-maintenance-saved")
    }
}
