// Moved from ios/README.md, where this suite was described (README line 148):
//
// Also described together with `GoogleSignInTests`: see the comment at the top of `GoogleSignInTests.swift`.

import XCTest

/// Intent (captain's backend plan, piece 5 done-when): "sign in, create a church, join by code, see the members, hand the
/// church over and delete my account, against the server". These journeys run against a local server named by PL_FIRSTRUN_SERVER
/// (TEST_RUNNER_PL_FIRSTRUN_SERVER to xcodebuild, which ios/Tools/with_local_server.sh sets), never the shared test server, which holds
/// the church's songs. They sign in with that server's test-only sign-in (Apple's own sheet cannot be driven here), the app reaches
/// it through -plServer, and they clean up the accounts they make. Without the variable they skip; a server it names that does not
/// answer fails them.
final class FirstRunUITests: UITestCase {
    private var server: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let address = ProcessInfo.processInfo.environment["PL_FIRSTRUN_SERVER"] ?? ""
        try XCTSkipIf(address.isEmpty, "PL_FIRSTRUN_SERVER is not set; run these through ios/Tools/with_local_server.sh")
        server = try XCTUnwrap(URL(string: address), "PL_FIRSTRUN_SERVER is not an address: \(address)")
        var request = URLRequest(url: server.appendingPathComponent("health"), timeoutInterval: 15)
        request.httpMethod = "GET"
        let ok = DispatchSemaphore(value: 0)
        var reachable = false
        URLSession.shared.dataTask(with: request) { _, response, _ in reachable = (response as? HTTPURLResponse)?.statusCode == 200; ok.signal() }.resume()
        ok.wait()
        // A failure here stops the test (continueAfterFailure is false), so the journey never runs against no server.
        XCTAssertTrue(reachable, "the server at \(address) does not answer /health")
    }

    func launch(_ id: String, name: String, extra: [String] = [], readsDeviceChoices: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        let choices = readsDeviceChoices ? [] : ["-myPart", "Chords", "-smallestTextSize", "14"]
        app.launchArguments = ["-plResetStore"] + choices + ["-plTestSignIn", id, "-plTestName", name, "-plServer", server.absoluteString] + extra
        app.launch()
        // Every journey here starts on Welcome. The first launch after an install can still be zooming in from the Home Screen when
        // launch() returns; a tap then finds no point to land on ({-1, -1}) and Welcome stays as it was (seen once in eighty runs).
        let welcome = app.buttons["I have an invite code"]
        let takesTaps = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: welcome)
        XCTAssertEqual(XCTWaiter().wait(for: [takesTaps], timeout: 15), .completed, "Welcome has opened and takes taps")
        return app
    }

    /// With `TEST_RUNNER_PL_SHOTS_DIR` set, keeps a picture of the screen for the change's evidence.
    func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Settings' first row reads as one button: the person's name, then the group and role (PLS-569).
    private func profileRow(_ app: XCUIApplication, endsWith words: String, timeout: TimeInterval = 5) -> Bool {
        let row = app.buttons["settings-profile"]
        guard row.waitForExistence(timeout: timeout) else { return false }
        return row.label.hasSuffix(words)
    }

    /// A pull asks the server now; the app's own 30-second round would bring the same answer if the drag did not catch.
    private func pull(_ app: XCUIApplication) {
        let page = app.scrollViews.firstMatch
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
    }

    // MARK: A second person, through the API

    struct Session { var token: String; var userID: String }

    func api(_ method: String, _ path: String, token: String? = nil, body: [String: Any]? = nil) -> (Int, [String: Any]?) {
        var request = URLRequest(url: URL(string: path, relativeTo: server)!, timeoutInterval: 20)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try? JSONSerialization.data(withJSONObject: body); request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let done = DispatchSemaphore(value: 0)
        var out: (Int, [String: Any]?) = (0, nil)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            out = ((response as? HTTPURLResponse)?.statusCode ?? 0, data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    /// A list answer: the status and the userIDs it names.
    private func apiUserIDs(_ path: String, token: String) -> (Int, [String]) {
        var request = URLRequest(url: URL(string: path, relativeTo: server)!, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let done = DispatchSemaphore(value: 0)
        var out: (Int, [String]) = (0, [])
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let rows = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
            out = ((response as? HTTPURLResponse)?.statusCode ?? 0, rows.compactMap { $0["userID"] as? String })
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    func signInThroughAPI(_ id: String, name: String) -> Session {
        let (_, json) = api("POST", "auth/test", body: ["appleUserID": id, "displayName": name])
        let user = json?["user"] as? [String: Any]
        return Session(token: json?["token"] as? String ?? "", userID: user?["id"] as? String ?? "")
    }

    /// A church on the server (New Life Church unless named) with this person as its admin, its one team and a live invite code.
    func makeChurch(for leader: Session, named name: String = "New Life Church") -> (id: String, teamID: String, code: String) {
        _ = api("PATCH", "me", token: leader.token, body: ["ageConfirmed16": true])
        let (_, church) = api("POST", "churches", token: leader.token, body: ["name": name, "country": "Netherlands", "firstTeamName": "Sunday band"])
        let churchID = church?["id"] as? String ?? ""
        // The invite, made by the leader through the API; the team id comes from the teams list.
        var request = URLRequest(url: URL(string: "churches/\(churchID)/teams", relativeTo: server)!)
        request.setValue("Bearer \(leader.token)", forHTTPHeaderField: "Authorization")
        let got = DispatchSemaphore(value: 0)
        var teamID = ""
        URLSession.shared.dataTask(with: request) { data, _, _ in
            teamID = ((data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [[String: Any]])?.first?["id"] as? String) ?? ""
            got.signal()
        }.resume()
        got.wait()
        let (_, invite) = api("POST", "churches/\(churchID)/invites", token: leader.token, body: ["teamID": teamID])
        return (churchID, teamID, invite?["code"] as? String ?? "")
    }

    // MARK: Journeys

    /// Create a church as a new person, see the invite, land on This Sunday as its leader, and see the server's member list.
    func testSignInCreateChurchAndSeeMembersThenDeleteTheAccount() {
        let id = "ui-leader-\(UUID().uuidString.prefix(8))"
        let app = launch(id, name: "Anna Visser")
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 5), "a fresh app opens on Welcome")
        app.buttons["Get started"].tap()
        app.buttons["choice-church"].tap()
        XCTAssertTrue(app.staticTexts["Create a church"].waitForExistence(timeout: 20), "signing in leads to Create a church")
        shoot(app, "create-church")
        let create = app.buttons["Sign in and create"]
        XCTAssertFalse(create.isEnabled, "nothing is created before the form is filled in")
        for (field, text) in [("church-name", "New Life Church"), ("church-country", "Netherlands")] {
            let f = app.textFields[field]
            f.tap()
            if let old = f.value as? String, !old.isEmpty, old != field { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            f.typeText(text)
        }
        app.staticTexts["Create a church"].tap()
        app.buttons["I am 16 or older"].tap()
        XCTAssertTrue(create.isEnabled)
        create.tap()
        app.chooseSignIn()
        XCTAssertTrue(app.staticTexts["Invite your team"].waitForExistence(timeout: 20), "a new church shows its invite")
        shoot(app, "invite")
        let code = app.staticTexts["invite-code-value"].label
        XCTAssertTrue(code.hasPrefix("Invite code "), "the invite shows the server's code: \(code)")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 10), "creating a church lands on This Sunday")
        XCTAssertTrue(app.buttons["Settings, Anna Visser"].exists, "you are the signed-in person")
        // PLS-442: a church started now shows the Getting started card, with a leader's five steps.
        XCTAssertTrue(app.staticTexts["guide-count"].waitForExistence(timeout: 10), "a new church shows its Getting started card")
        XCTAssertTrue(app.staticTexts["guide-count"].label.hasSuffix("of 5 done"))
        app.buttons["Settings, Anna Visser"].tap()
        XCTAssertTrue(profileRow(app, endsWith: "New Life Church · Leader"), "the church and role come from the server")
        shoot(app, "settings-leader")
        // Delete my account: the sole admin of an empty church may leave, and first run shows again.
        app.buttons["delete-account"].tap()
        app.buttons.matching(identifier: "delete-erase").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 20), "after deleting the account first run shows")
    }

    /// Intent (PLS-265, "Signed in on any first-run step, the page says Signed in with ..., with Sign out and Delete this account"): a person
    /// whose sign-in found no group is not stuck: first run names the sign-in, Sign out opens the sign-in sheet, and Delete asks what to keep.
    func testFirstRunShowsWhoIsSignedInWithSignOutAndDelete() {
        let id = "ui-stuck-\(UUID().uuidString.prefix(8))"
        // "I already have an account" signs in only an account the server knows, so the account (with no group) is made first.
        _ = signInThroughAPI(id, name: "Gerrit Stuck")
        let app = launch(id, name: "Gerrit Stuck")
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 20), "a sign-in with no group goes on to choose")
        XCTAssertTrue(app.staticTexts["first-run-signed-in"].exists, "first run says who is signed in")
        shoot(app, "first-run-signed-in")
        app.buttons["first-run-delete"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "delete-keep").firstMatch.waitForExistence(timeout: 5), "Delete offers to keep the songs")
        XCTAssertTrue(app.buttons.matching(identifier: "delete-erase").firstMatch.exists, "and to erase the device")
        shoot(app, "first-run-delete-options")
        app.assertQuestion(pointsAt: app.buttons["first-run-delete"], "first run's Delete this account")
        app.buttons.matching(identifier: "delete-erase").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 20), "the account is gone and Welcome shows")
    }

    /// Intent (PLS-612, "On an iPad, Settings, Sign out, Delete my account and Start over name the device the person holds (this iPad), and
    /// an iPhone keeps its words"): a signed-in church admin's Sign out and Delete my account say they erase this iPad on an iPad and
    /// this iPhone on an iPhone.
    func testSignOutAndDeleteInSettingsNameTheDeviceThePersonHolds() {
        let leaderID = "ui-device-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        _ = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }

        let app = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 20), "signed in, Settings shows the leader's church")
        let signOut = app.buttons["sign-out"]
        app.reveal(signOut)
        signOut.tap()
        let signOutErase = app.buttons.matching(identifier: "sign-out-erase").firstMatch
        XCTAssertTrue(signOutErase.waitForExistence(timeout: 5), "Sign out asks what stays")
        shoot(app, "sign-out-options")
        XCTAssertEqual(signOutErase.label, "Sign out and erase this \(thisDevice)")
        app.assertQuestion(pointsAt: signOut, "Sign out")
        XCTAssertEqual(app.words(naming: otherDevice).count, 0, "no words in Sign out name the \(otherDevice)")
        // A tap outside the question closes it and chooses nothing, as on This Sunday's confirmations.
        let outside = app.otherElements.matching(identifier: "PopoverDismissRegion").allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertFalse(outside.isEmpty, "no place outside the Sign out question to tap")
        outside.last?.tap()
        XCTAssertTrue(signOutErase.waitForNonExistence(timeout: 5), "the Sign out question closed")

        let delete = app.buttons["delete-account"]
        app.reveal(delete)
        delete.tap()
        let deleteErase = app.buttons.matching(identifier: "delete-erase").firstMatch
        XCTAssertTrue(deleteErase.waitForExistence(timeout: 5), "Delete asks what stays")
        shoot(app, "delete-options")
        XCTAssertEqual(deleteErase.label, "Delete and erase this \(thisDevice)")
        app.assertQuestion(pointsAt: delete, "Delete my account")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Erasing this \(thisDevice) also removes")).firstMatch.exists,
                      "the question says what erasing this \(thisDevice) removes")
        XCTAssertEqual(app.words(naming: otherDevice).count, 0, "no words in Delete name the \(otherDevice)")
        deleteErase.tap()
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 20), "the account is gone and Welcome shows")
    }

    /// Intent (PLS-11, PRD K acceptance): "A UI test starts a band, invites a member and posts a note" and "A band never shows CCLI,
    /// SongSelect, devotion, prayer or Sunday words". Start a band as a new person, see its invite, have a member join by that code,
    /// and post a note on the band's own tabs.
    func testStartABandInviteAMemberAndPostANote() {
        let id = "ui-band-\(UUID().uuidString.prefix(8))"
        let app = launch(id, name: "Sam Mulder")
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["choice-band"].waitForExistence(timeout: 5), "a new person can start a band")
        app.buttons["choice-band"].tap()
        XCTAssertTrue(app.staticTexts["Start your band"].waitForExistence(timeout: 5))
        shoot(app, "start-band")
        XCTAssertFalse(app.textFields["church-country"].exists || app.textFields["church-ccli"].exists, "a band has no country and no CCLI licence")
        let start = app.buttons["Sign in and start"]
        XCTAssertFalse(start.isEnabled, "nothing starts before the form is filled in")
        for (field, text) in [("band-name", "The Wanderers"), ("band-part", "Drums")] {
            let f = app.textFields[field]
            f.tap()
            f.typeText(text)
        }
        app.staticTexts["Start your band"].tap()
        app.buttons["I am 16 or older"].tap()
        XCTAssertTrue(start.isEnabled)
        start.tap()
        app.chooseSignIn()
        XCTAssertTrue(app.staticTexts["Invite your band"].waitForExistence(timeout: 20), "a new band shows its invite")
        shoot(app, "band-invite")
        let code = String(app.staticTexts["invite-code-value"].label.dropFirst("Invite code ".count)).filter { !$0.isWhitespace }
        XCTAssertEqual(code.count, 6, "the invite shows the server's code")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Next gig"].waitForExistence(timeout: 10), "a band lands on its own first page")
        XCTAssertTrue(app.section("Gigs").waitForExistence(timeout: 5) && app.section("Band").exists, "the tabs, or an iPad's sidebar, follow the band")
        XCTAssertFalse(app.section("Sunday").exists || app.section("Team").exists)

        // A bandmate joins with the code, through the API, and is listed with their part.
        let ruth = signInThroughAPI("ui-bandmate-\(UUID().uuidString.prefix(8))", name: "Ruth Jansen")
        _ = api("PATCH", "me", token: ruth.token, body: ["ageConfirmed16": true])
        let (_, preview) = api("GET", "invites/\(code)", token: ruth.token)
        XCTAssertEqual(preview?["kind"] as? String, "band")
        XCTAssertEqual(api("POST", "invites/\(code)/accept", token: ruth.token).0, 200)

        app.section("Band").tap()
        XCTAssertTrue(app.staticTexts["The Wanderers"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Band · 1 person"].waitForExistence(timeout: 5), "the band starts with its starter")
        pull(app)
        XCTAssertTrue(app.staticTexts["Band · 2 people"].waitForExistence(timeout: 20), "the band page names its kind and size")
        XCTAssertTrue(app.staticTexts["Nothing in the feed yet. Share a note with the band, or a leader can pin an announcement."].exists)
        app.buttons["New note"].tap()
        let text = app.descendants(matching: .any)["post-text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("New intro for Rising Sun: four bars of guitar alone, then all in.")
        XCTAssertTrue(app.buttons["Post to The Wanderers"].isEnabled)
        XCTAssertTrue(app.staticTexts["Note"].exists || app.buttons["Note"].exists, "a band posts a note")
        shoot(app, "band-new-note")
        app.buttons["Post to The Wanderers"].tap()
        XCTAssertTrue(app.staticTexts["New intro for Rising Sun: four bars of guitar alone, then all in."].waitForExistence(timeout: 10), "the note is in the feed")
        shoot(app, "band-feed")
        for word in ["CCLI", "SongSelect", "devotion", "prayer", "Pray", "Sunday"] {
            XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", word)).count, 0, "a band reads \(word)")
        }
        app.terminate()
        // Tidy up: the bandmate leaves the server first, so the band's only leader may delete the account too.
        XCTAssertEqual(api("DELETE", "me", token: ruth.token).0, 204)
        XCTAssertEqual(api("DELETE", "me", token: signInThroughAPI(id, name: "Sam Mulder").token).0, 204)
    }

    /// A member joins by code and appears in the leader's list; the leader hands the church over and may then delete the account.
    func testJoinByCodeThenHandOverThenDelete() {
        let leaderID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        let (churchID, _, code) = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }
        XCTAssertFalse(churchID.isEmpty)
        XCTAssertEqual(code.count, 6)

        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        let join = app.buttons["Sign in and join"]
        XCTAssertFalse(join.isEnabled, "Join waits for a whole code")
        let field = app.textFields["invite-code"]
        field.tap()
        field.typeText(String(code.lowercased().prefix(5)))
        XCTAssertFalse(join.isEnabled)
        field.typeText(String(code.lowercased().suffix(1)))
        XCTAssertEqual(field.value as? String, InviteShape.format(code), "the code takes the design's shape as you type")
        shoot(app, "join-code")
        XCTAssertFalse(join.isEnabled, "the age line comes first")
        app.buttons["I am 16 or older"].tap()
        join.tap()
        app.chooseSignIn()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20), "joining lands on This Sunday")
        // PLS-442: a person who joins now gets the member's four steps.
        XCTAssertTrue(app.staticTexts["guide-count"].waitForExistence(timeout: 10), "joining shows the Getting started card")
        XCTAssertTrue(app.staticTexts["guide-count"].label.hasSuffix("of 4 done"))
        app.buttons["Settings, Daniel Bakker"].tap()
        XCTAssertTrue(profileRow(app, endsWith: "New Life Church · Member"), "you joined as a member")
        XCTAssertFalse(app.buttons["hand-over"].exists, "only the church admin hands a church over")
        app.terminate()

        // The leader's phone: Members lists both people, and the church goes to the member.
        let lead = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "team-members"])
        lead.buttons["I have an invite code"].tap()
        lead.signInFromInviteCode()
        XCTAssertTrue(lead.staticTexts["2 members"].waitForExistence(timeout: 20), "the leader sees both people from the server")
        XCTAssertTrue(lead.staticTexts["Daniel Bakker"].exists)
        shoot(lead, "members")
        lead.terminate()
        let again = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "settings"])
        again.buttons["I have an invite code"].tap()
        again.signInFromInviteCode()
        XCTAssertTrue(again.buttons["hand-over"].waitForExistence(timeout: 20), "the church admin can hand the church over")
        again.buttons["hand-over"].tap()
        again.buttons["Daniel Bakker, Member"].tap()
        shoot(again, "hand-over")
        again.buttons["Hand over to Daniel Bakker"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: again.buttons["hand-over"])
        waitForExpectations(timeout: 20)
        let (_, mine) = api("GET", "churches/\(churchID)", token: leader.token)
        XCTAssertEqual(mine?["role"] as? String, "leader", "the server made the old admin a leader")
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        XCTAssertEqual(api("DELETE", "me", token: member.token).0, 409, "the new admin is the last admin of a church with another member")
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
        XCTAssertEqual(api("DELETE", "me", token: member.token).0, 204, "once alone, the new admin can delete the account")
    }

    /// Intent (live validation of the code lookup's answer): a signed-in person who types a live code, with the keyboard up, sees the group
    /// the code opens and its age line above the bottom button without scrolling, so a tap on the age line turns Join on and they can join.
    func testASignedInPersonSeesTheCodesGroupAboveTheBottomButtonAndJoins() {
        let leaderID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        let (_, _, code) = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }
        XCTAssertEqual(code.count, 6)

        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        // "I already have an account" signs in only an account the server knows, so the account (with no group) is made first.
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer { _ = api("DELETE", "me", token: member.token) }
        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 20), "a sign-in with no group goes on to choose")
        app.buttons["Join with a code or link"].tap()
        let field = app.textFields["invite-code"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(code.lowercased())
        let age = app.buttons["I am 16 or older"]
        XCTAssertTrue(age.waitForExistence(timeout: 20), "the code's group shows once looked up")
        // XCUITest scrolls an element into view before it taps it, so where the age line sits is checked before any tap.
        let join = app.buttons["Join"]
        let above = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in age.frame.maxY <= join.frame.minY }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [above], timeout: 5), .completed,
                       "the age line comes into view above the bottom button by itself: age \(age.frame), Join \(join.frame)")
        shoot(app, "join-signed-in-preview")
        age.tap()
        XCTAssertTrue(join.isEnabled, "the age line turns Join on")
        join.tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20), "joining lands on This Sunday")
    }

    /// Intent (PLS-47, the captain: "as an admin, I want to be able to delete person and rename church name ... for example i want to
    /// rename Praise Church into Praise"). The church admin renames Praise Church to Praise and removes Daniel from Settings, and the
    /// server's own answers agree.
    func testTheChurchAdminRenamesTheChurchAndRemovesAPerson() {
        let leaderID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        let church = makeChurch(for: leader, named: "Praise Church")
        let member = signInThroughAPI("ui-member-\(UUID().uuidString.prefix(8))", name: "Daniel Bakker")
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")
        defer { _ = api("DELETE", "me", token: member.token); _ = api("DELETE", "me", token: leader.token) }

        let app = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 20), "the church admin can rename the church")
        XCTAssertTrue(profileRow(app, endsWith: "Praise Church · Leader"))
        app.swipeUp(); app.swipeUp(); app.swipeUp()
        shoot(app, "settings-church")

        // Rename: the sheet starts from the church's name, and Praise is saved on the server for everyone in the church.
        app.buttons["rename-group"].tap()
        let field = app.textFields["group-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Praise Church", "the sheet starts from the name the church has")
        XCTAssertFalse(app.buttons["save-group-name"].isEnabled, "an unchanged name has nothing to save")
        field.tap()
        app.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: " Church".count), into: field)
        XCTAssertEqual(field.value as? String, "Praise")
        shoot(app, "rename")
        app.buttons["save-group-name"].tap()
        let closed = NSPredicate(format: "exists == false")
        expectation(for: closed, evaluatedWith: field)
        waitForExpectations(timeout: 20)
        XCTAssertEqual(api("GET", "churches/\(church.id)", token: member.token).1?["name"] as? String, "Praise", "the server renamed the church for its members")

        // Remove: Daniel is picked and removed, and the server no longer lets him into the church.
        app.buttons["remove-member"].tap()
        XCTAssertTrue(app.buttons["Daniel Bakker, Member"].waitForExistence(timeout: 5), "the sheet lists everyone else")
        XCTAssertFalse(app.buttons["remove-confirm"].isEnabled, "nobody is removed before someone is picked")
        app.buttons["Daniel Bakker, Member"].tap()
        shoot(app, "remove")
        app.buttons["Remove Daniel Bakker"].tap()
        expectation(for: closed, evaluatedWith: app.buttons["remove-confirm"])
        waitForExpectations(timeout: 20)
        XCTAssertEqual(api("GET", "churches/\(church.id)", token: member.token).0, 404, "the server took Daniel out of the church")

        // Every place the app names the church reads Praise, and Members lists only the people left.
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        XCTAssertTrue(profileRow(app, endsWith: "Praise · Leader"), "Settings names the church Praise")
        shoot(app, "settings-renamed")
        app.section("Team").tap()
        app.buttons["Members"].tap()
        XCTAssertTrue(app.staticTexts["1 member"].waitForExistence(timeout: 5), "Members counts only the people left")
        XCTAssertFalse(app.staticTexts["Daniel Bakker"].exists)
        XCTAssertTrue(app.buttons["Leave Praise"].exists, "the leave button names the church Praise")
        shoot(app, "members-after")
    }

    /// Intent (PLS-172: sign in with a Google account beside Sign in with Apple, in one sign-in sheet with Apple first and Google
    /// under it, and Settings shows which sign-in was used). A returning leader picks Google.
    /// The local server has one test-only sign-in, which both buttons reach in a test run; Google's own page is checked by hand.
    func testSigningInWithGoogleFromTheSheetAndSettingsSaysGoogle() {
        let leaderID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        _ = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }

        let app = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.openSignInSheetFromInviteCode()
        let apple = app.buttons["sign-in-apple"], google = app.buttons["sign-in-google"]
        XCTAssertTrue(google.waitForExistence(timeout: 10), "the sign-in sheet offers Google")
        XCTAssertEqual(apple.label, "Sign in with Apple")
        XCTAssertEqual(google.label, "Sign in with Google")
        XCTAssertLessThan(apple.frame.maxY, google.frame.minY, "Apple comes first and Google under it")
        shoot(app, "sign-in-sheet")
        google.tap()
        XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 20), "signed in, Settings shows the leader's church")
        // Settings is drawn under the sheet while the sheet slides away, so the sheet can still be there when Settings first shows
        // (the nightly run, 2026-11-28, and one run in ten on a task's simulator): it is given time to go, not read at that moment.
        XCTAssertTrue(google.waitForNonExistence(timeout: 5), "the sheet goes once the person is signed in")
        let signOut = app.buttons["sign-out"]
        for _ in 0..<6 where !signOut.isHittable { app.swipeUp() }
        XCTAssertTrue(signOut.label.contains("Signed in with Google"), "Settings says which sign-in was used: \(signOut.label)")
        shoot(app, "settings-signed-in-with-google")
    }

    /// Intent (PLS-265, "link Google and Apple in Settings"): a signed-in person adds their other sign-in, and Settings then lists both
    /// as linked. The local server's test-only link stands in for Apple's and Google's own pages, which are checked by hand.
    func testLinkingTheOtherSignInInSettings() {
        let leaderID = "ui-link-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(leaderID, name: "Anna Visser")
        _ = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }

        let app = launch(leaderID, name: "Anna Visser", extra: ["-plRoute", "settings"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 20), "signed in, Settings shows the leader's church")
        let link = app.buttons["link-google"]
        for _ in 0..<8 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable, "Settings offers to link the sign-in that is not linked yet")
        XCTAssertEqual(link.label, "Link Google sign-in")
        XCTAssertTrue(app.descendants(matching: .any)["link-apple"].label.contains("Linked"), "the sign-in used is shown as linked")
        shoot(app, "settings-sign-ins-before")
        link.tap()
        let linked = app.descendants(matching: .any)["link-google"]
        let both = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Linked'"), object: linked)
        XCTAssertEqual(XCTWaiter().wait(for: [both], timeout: 15), .completed, "after linking, Google reads Linked")
        shoot(app, "settings-sign-ins-after")
    }

    /// Intent (PREB-23): "In a church on the server with no leader set for this Sunday, the empty lineup card reads 'The leader
    /// hasn't published this Sunday's songs yet.'" It read "The hasn't published"; the script note's title read "The's script note".
    /// Once a leader is set, both name them by first name.
    func testThisSundaySaysTheLeaderUntilALeaderIsSet() {
        let leader = signInThroughAPI("ui-lead-\(UUID().uuidString.prefix(8))", name: "Anna Visser")
        let church = makeChurch(for: leader)
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer {
            _ = api("DELETE", "me", token: member.token)
            _ = api("DELETE", "me", token: leader.token)
        }
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")

        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20), "a member with a church lands on This Sunday")
        func scriptNote(_ title: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }

        // The church has no Sunday on the server yet.
        let noLeader = app.staticTexts["The leader hasn't published this Sunday's songs yet."]
        XCTAssertTrue(noLeader.waitForExistence(timeout: 5), "no Sunday yet: the card says the leader")
        shoot(app, "no-sunday")

        // A Sunday with a script note and no leader set, published because the server sends a member no Sunday before that.
        let date = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 10, minute: 0, weekday: 1), matchingPolicy: .nextTime)!
        let (_, sunday) = api("POST", "churches/\(church.id)/sundays", token: leader.token,
                              body: ["teamID": church.teamID, "serviceAt": ISO8601DateFormatter().string(from: date), "scriptNote": "Pray first"])
        let sundayID = sunday?["id"] as? String ?? ""
        XCTAssertFalse(sundayID.isEmpty)
        XCTAssertEqual(api("POST", "churches/\(church.id)/sundays/\(sundayID)/publish", token: leader.token).0, 200)
        pull(app)
        XCTAssertTrue(scriptNote("The leader's script note").waitForExistence(timeout: 40), "no leader set: the script note says the leader")
        XCTAssertTrue(noLeader.exists, "no leader set: the card says the leader")
        shoot(app, "no-leader")

        // The leader is set for this Sunday.
        XCTAssertLessThan(api("PUT", "churches/\(church.id)/sundays/\(sundayID)/roles", token: leader.token,
                              body: ["roles": [["userID": leader.userID, "roleName": "Leader"]]]).0, 300)
        pull(app)
        XCTAssertTrue(scriptNote("Anna's script note").waitForExistence(timeout: 40), "a leader set: the script note names them")
        XCTAssertTrue(app.staticTexts["Anna hasn't published this Sunday's songs yet."].exists, "a leader set: the card names them")
        shoot(app, "leader-set")
    }

    /// Intent (PREB-25): "When the server ends a person's session while This Sunday is on screen and their church has no Sunday
    /// saved, the app goes back to Welcome without crashing." Deleting the account is the way a test can end a session on the server.
    func testASessionEndingOnThisSundayWithNoSundaySavedGoesBackToWelcome() {
        let leader = signInThroughAPI("ui-lead-\(UUID().uuidString.prefix(8))", name: "Anna Visser")
        let church = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")
        // The app saves the feed right after the schedule, so the announcement on This Sunday says the empty schedule is saved.
        XCTAssertEqual(api("POST", "churches/\(church.id)/teams/\(church.teamID)/posts", token: leader.token, body: ["kind": "announcement", "body": "Rehearsal at nine"]).0, 200)

        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20), "a member with a church lands on This Sunday")
        shoot(app, "session-signed-in")
        pull(app)
        XCTAssertTrue(app.staticTexts["Rehearsal at nine"].waitForExistence(timeout: 40), "a sync round has saved the church's schedule")
        XCTAssertTrue(app.staticTexts["The leader hasn't published this Sunday's songs yet."].exists, "the church has no Sunday")
        shoot(app, "session-on-this-sunday")

        XCTAssertEqual(api("DELETE", "me", token: member.token).0, 204, "the server ends the member's session")
        pull(app)
        XCTAssertTrue(app.staticTexts["Your songs, in your key, ready to play."].waitForExistence(timeout: 40), "the app goes back to Welcome")
        shoot(app, "session-welcome")
    }

    /// Intent (PREB-26): "In a church on the server, the Schedule's 'Can't make it? Tell ...' button and its alert name that Sunday's
    /// leader, or 'the leader' when none is set, and never the sample church's Anna." In a church led by Lea they read Anna.
    /// A member who leads a Sunday themselves reads "the leader" too, not their own name.
    func testScheduleTellsEachSundaysLeaderAndNeverTheSampleChurchs() {
        let lea = signInThroughAPI("ui-lead-\(UUID().uuidString.prefix(8))", name: "Lea Leader")
        let church = makeChurch(for: lea)
        let mia = signInThroughAPI("ui-member-\(UUID().uuidString.prefix(8))", name: "Mia Mulder")
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer {
            _ = api("DELETE", "me", token: member.token)
            _ = api("DELETE", "me", token: mia.token)
            _ = api("DELETE", "me", token: lea.token)
        }
        for person in [mia, member] {
            _ = api("PATCH", "me", token: person.token, body: ["ageConfirmed16": true])
            XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: person.token).0, 200, "they join the church")
        }

        // A Sunday a week, each published because the server sends a member no Sunday before that.
        var date = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 10, minute: 0, weekday: 1), matchingPolicy: .nextTime)!
        func sunday(_ roles: [(Session, String)]) -> String {
            let (_, made) = api("POST", "churches/\(church.id)/sundays", token: lea.token,
                                body: ["teamID": church.teamID, "serviceAt": ISO8601DateFormatter().string(from: date)])
            date = Calendar.current.date(byAdding: .day, value: 7, to: date)!
            let id = made?["id"] as? String ?? ""
            XCTAssertFalse(id.isEmpty)
            XCTAssertLessThan(api("PUT", "churches/\(church.id)/sundays/\(id)/roles", token: lea.token,
                                  body: ["roles": roles.map { ["userID": $0.0.userID, "roleName": $0.1] }]).0, 300)
            XCTAssertEqual(api("POST", "churches/\(church.id)/sundays/\(id)/publish", token: lea.token).0, 200)
            return id
        }
        let ledByLea = sunday([(lea, "Leader"), (member, "Keys")])
        let ledByMia = sunday([(mia, "Leader"), (member, "Keys")])
        let noLeader = sunday([(member, "Keys")])
        let ledByMe = sunday([(member, "Leader"), (member, "Keys")])

        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20), "a member with a church lands on This Sunday")
        pull(app)
        XCTAssertTrue(app.staticTexts["You're scheduled this Sunday"].waitForExistence(timeout: 40), "the member's Sundays arrive from the server")
        app.buttons["See schedule"].tap()

        func check(_ sundayID: String, tells who: String, shot: String) {
            let card = app.descendants(matching: .any)["service-\(sundayID.uppercased())"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10), "the Sunday is on the Schedule")
            let button = card.buttons["Can't make it? Tell \(who)"]
            // Only the next date shows whole; a folded row opens on a tap.
            if !button.exists { card.tap() }
            XCTAssertTrue(button.waitForExistence(timeout: 5), "the opened Sunday has no Can't make it button")
            XCTAssertTrue(button.exists, "the button names \(who)")
            button.tap()
            let alert = app.alerts["Can't make it?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "the button opens the alert")
            XCTAssertTrue(alert.buttons["Tell \(who)"].exists, "the alert names \(who)")
            shoot(app, "alert-\(shot)")
            alert.buttons["Cancel"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "Cancel closes the alert without telling anyone")
            XCTAssertTrue(button.exists, "nothing was sent, so the button still offers to tell \(who)")
            shoot(app, "card-\(shot)")
        }
        check(ledByLea, tells: "Lea", shot: "lea")
        check(ledByMia, tells: "Mia", shot: "mia")
        check(noLeader, tells: "the leader", shot: "no-leader")
        check(ledByMe, tells: "the leader", shot: "led-by-me")
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Anna'")).count, 0, "the sample church's leader is nowhere on the Schedule")

        // Intent (PLS-289): Tell sends the notice through the server, and the button then offers to take it back.
        let card = app.descendants(matching: .any)["service-\(ledByLea.uppercased())"].firstMatch
        XCTAssertTrue(card.buttons["Can't make it? Tell Lea"].waitForExistence(timeout: 5))
        card.buttons["Can't make it? Tell Lea"].tap()
        app.alerts["Can't make it?"].buttons["Tell Lea"].tap()
        XCTAssertTrue(card.buttons["You told Lea you can't make it. Undo"].waitForExistence(timeout: 5), "the card says Lea was told")
        shoot(app, "told-lea")
        let told = NSPredicate { _, _ in self.apiUserIDs("churches/\(church.id)/sundays/\(ledByLea)/unavailable", token: lea.token).1 == [member.userID] }
        wait(for: [XCTNSPredicateExpectation(predicate: told, object: nil)], timeout: 30)
    }

    /// The rows of a list answer, such as away ranges.
    func apiRows(_ path: String, token: String) -> [[String: Any]] {
        var request = URLRequest(url: URL(string: path, relativeTo: server)!, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let done = DispatchSemaphore(value: 0)
        var rows: [[String: Any]] = []
        URLSession.shared.dataTask(with: request) { data, _, _ in
            rows = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
            done.signal()
        }.resume()
        done.wait()
        return rows
    }

    /// Intent (PLS-327): "Members mark dates they can't serve ahead of time; the leader sees them while filling the rota." A member marks
    /// today away on the Schedule, the server keeps it, and the leader's Schedule and rota editor show the member away on today's date.
    func testAMemberMarksAnAwayDayAndTheLeaderSeesItWhileFillingTheRota() {
        let leadID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let lea = signInThroughAPI(leadID, name: "Lea Leader")
        let church = makeChurch(for: lea)
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer {
            _ = api("DELETE", "me", token: member.token)
            _ = api("DELETE", "me", token: lea.token)
        }
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")

        // A service late today, Lea leading and Daniel on keys, published so the member has it too.
        let tonight = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: .now)!
        let (_, made) = api("POST", "churches/\(church.id)/sundays", token: lea.token,
                            body: ["teamID": church.teamID, "serviceAt": ISO8601DateFormatter().string(from: tonight)])
        let sundayID = made?["id"] as? String ?? ""
        XCTAssertLessThan(api("PUT", "churches/\(church.id)/sundays/\(sundayID)/roles", token: lea.token,
                              body: ["roles": [["userID": lea.userID, "roleName": "Leader"], ["userID": member.userID, "roleName": "Keys"]]]).0, 300)
        XCTAssertEqual(api("POST", "churches/\(church.id)/sundays/\(sundayID)/publish", token: lea.token).0, 200)

        // The member marks today away from the Schedule.
        var app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20))
        pull(app)
        XCTAssertTrue(app.staticTexts["You're scheduled this Sunday"].waitForExistence(timeout: 40), "the member's date arrives from the server")
        app.buttons["See schedule"].tap()
        app.buttons["away-dates"].tap()
        XCTAssertTrue(app.staticTexts["No away dates yet."].waitForExistence(timeout: 5), "the sheet opens with nothing marked")
        shoot(app, "away-member-empty")
        app.buttons["away-add"].tap()
        let today = { () -> String in
            let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
            return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        }()
        XCTAssertTrue(app.descendants(matching: .any)["away-\(today)/\(today)"].waitForExistence(timeout: 5), "today joins the list")
        shoot(app, "away-member-marked")
        let kept = NSPredicate { _, _ in
            self.apiRows("me/away", token: member.token).map { "\($0["startsOn"] ?? "")/\($0["endsOn"] ?? "")" } == ["\(today)/\(today)"]
        }
        wait(for: [XCTNSPredicateExpectation(predicate: kept, object: nil)], timeout: 30)
        XCTAssertEqual(apiUserIDs("churches/\(church.id)/away", token: lea.token).1, [member.userID], "the server lists him for the leader")
        app.buttons["Close"].firstMatch.tap()
        app.terminate()

        // The leader opens the rota and sees him away on the date, on his part, in the editor and on his chip.
        app = launch(leadID, name: "Lea Leader")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20))
        pull(app)
        XCTAssertTrue(app.staticTexts["You're scheduled this Sunday"].waitForExistence(timeout: 40), "the leader's date arrives from the server")
        app.buttons["See schedule"].tap()
        let card = app.descendants(matching: .any)["service-\(sundayID.uppercased())"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(card.staticTexts["1 away"].waitForExistence(timeout: 40), "the leader's full refresh brings the away day")
        XCTAssertTrue(card.descendants(matching: .any)["Keys, Daniel Bakker, away"].exists, "his part says so")
        shoot(app, "away-leader-schedule")
        card.buttons["Edit \(Self.longDate(tonight))"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["away-line"].waitForExistence(timeout: 5), "the rota editor names who is away")
        XCTAssertTrue(app.staticTexts["Away this day: Daniel"].exists)
        app.descendants(matching: .any)["assign-Keys"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Daniel Bakker, away"].waitForExistence(timeout: 5), "his chip is marked away")
        shoot(app, "away-leader-editor")
    }

    /// Intent (the captain's words): "A person's key, capo, chord marks and added chords on a starter song reach their other phones and
    /// iPads, as they do on a group's own songs." Their other phone has sent its settings for Holy, Holy, Holy, a starter song the app
    /// carries, as that phone's sync sends them (`PUT me/starter-prefs/holy`; `SyncLiveTests` sends them from the app). This phone, new to
    /// the person, signs in and its chart shows them: key E with capo 2, so the shapes read as written in D, the D on "Holy" played as G,
    /// and the A added over the second "holy,".
    func testStarterSongSettingsFromThePersonsOtherPhoneShowOnTheirChart() {
        let id = "ui-starter-\(UUID().uuidString.prefix(8))"
        let anna = signInThroughAPI(id, name: "Anna Visser")
        _ = makeChurch(for: anna)
        defer { _ = api("DELETE", "me", token: anna.token) }
        let mark: [String: Any] = ["sectionIndex": 0, "lineIndex": 0, "segmentIndex": 0, "chord": "D", "word": "Holy", "action": "swap", "swapTo": "G"]
        let added: [String: Any] = ["sectionIndex": 0, "lineIndex": 0, "offset": 6, "chord": "A", "word": "holy,"]
        let (saved, _) = api("PUT", "me/starter-prefs/holy", token: anna.token, body: ["viewKey": "E", "capo": 2, "chordMarks": [mark], "addedChords": [added]])
        XCTAssertEqual(saved, 200, "the other phone's settings are on the server")

        let app = launch(id, name: "Anna Visser", extra: ["-plRoute", "song-holy"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.buttons["Key, E"].waitForExistence(timeout: 40), "the chart opens in the key the person chose on their other phone")
        XCTAssertTrue(app.buttons["Capo, 2"].exists, "with their capo")
        shoot(app, "starter-settings-other-phone")
    }

    /// Intent (PLS-569, the captain's ask "introduce profile to edit their name"): a person who signed in with no name is asked for one before
    /// their church is made, Settings shows that name in a profile row, and Profile changes it on the server. The word filter holds a name back.
    func testAPersonWithNoNameIsAskedForItThenChangesItInProfile() {
        let id = "ui-profile-\(UUID().uuidString.prefix(8))"
        defer { _ = api("DELETE", "me", token: signInThroughAPI(id, name: "").token) }
        let app = launch(id, name: "")
        app.buttons["Get started"].tap()
        app.buttons["choice-church"].tap()
        XCTAssertTrue(app.staticTexts["Create a church"].waitForExistence(timeout: 20))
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

        // Asked once, before the church is made.
        let name = app.textFields["profile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 20), "a person named Member is asked for a name before the church is made")
        XCTAssertFalse(app.buttons["save-profile-name"].isEnabled, "an empty name cannot be saved")
        shoot(app, "add-your-name")
        name.tap()
        name.typeText("Roj Carranza")
        app.buttons["save-profile-name"].tap()
        XCTAssertTrue(app.staticTexts["Invite your team"].waitForExistence(timeout: 30), "the church is made once the name is saved")
        XCTAssertEqual(api("GET", "me", token: signInThroughAPI(id, name: "").token).1?["displayName"] as? String, "Roj Carranza", "the server holds the name")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 10))

        // Settings shows the name in a row that opens Profile.
        app.buttons["Settings, Roj Carranza"].tap()
        XCTAssertTrue(profileRow(app, endsWith: "New Life Church · Leader", timeout: 10))
        XCTAssertTrue(app.buttons["settings-profile"].label.hasPrefix("Roj Carranza"))
        shoot(app, "settings-profile-row")
        app.buttons["settings-profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10), "the row opens Profile")
        let field = app.textFields["profile-name"]
        XCTAssertEqual(field.value as? String, "Roj Carranza", "Profile starts from the current name")
        XCTAssertFalse(app.buttons["save-profile-name"].isEnabled, "an unchanged name has nothing to save")
        shoot(app, "profile")

        // A word the feed refuses is held back with a message; a good one is saved.
        field.tap()
        field.typeText(" bitch")
        app.buttons["save-profile-name"].tap()
        XCTAssertTrue(app.staticTexts["This name has a word that is not allowed in a group. Change it and try again."].waitForExistence(timeout: 5), "a filtered word is held back with a message")
        XCTAssertEqual(api("GET", "me", token: signInThroughAPI(id, name: "").token).1?["displayName"] as? String, "Roj Carranza", "nothing was sent")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: " bitch".count))
        field.typeText(" Jr")
        app.buttons["save-profile-name"].tap()
        let saved = NSPredicate { _, _ in self.api("GET", "me", token: self.signInThroughAPI(id, name: "").token).1?["displayName"] as? String == "Roj Carranza Jr" }
        wait(for: [XCTNSPredicateExpectation(predicate: saved, object: nil)], timeout: 30)
        app.buttons["BackButton"].tap()
        XCTAssertTrue(app.buttons["settings-profile"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["settings-profile"].label.hasPrefix("Roj Carranza Jr"), "Settings reads the new name: \(app.buttons["settings-profile"].label)")
        shoot(app, "settings-profile-renamed")
    }

    // MARK: Profile photo

    /// A solid-colour square JPEG with no metadata, the kind the server accepts.
    private func solidJPEG(_ color: UIColor, side: Int = 64) -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in color.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: side, height: side)) }
        let bytes = [UInt8](image.jpegData(compressionQuality: 0.9)!)
        var out: [UInt8] = [0xFF, 0xD8]
        var i = 2
        while i + 3 < bytes.count, bytes[i] == 0xFF, bytes[i + 1] != 0xDA {
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            let marker = bytes[i + 1]
            if !(marker == 0xE1 || (0xE3...0xED).contains(marker) || marker == 0xEF || marker == 0xFE) { out += bytes[i..<(i + 2 + length)] }
            i += 2 + length
        }
        return Data(out + bytes[i...])
    }

    private func putPhoto(_ jpeg: Data, token: String) -> Int {
        var request = URLRequest(url: server.appendingPathComponent("me/photo"), timeoutInterval: 20)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.httpBody = jpeg
        let done = DispatchSemaphore(value: 0)
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in status = (response as? HTTPURLResponse)?.statusCode ?? 0; done.signal() }.resume()
        done.wait()
        return status
    }

    /// How many pixels of a picture of the screen are strongly this colour: a photo drawn in an avatar fills a disc with it, initials never do.
    private func pixels(_ app: XCUIApplication, red: Bool) -> Int {
        guard let cg = app.screenshot().image.cgImage else { return 0 }
        var rgba = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let context = CGContext(data: &rgba, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        var count = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let (r, g, b) = (Int(rgba[i]), Int(rgba[i + 1]), Int(rgba[i + 2]))
            if red ? (r > 190 && g < 90 && b < 90) : (b > 190 && r < 90 && g < 110) { count += 1 }
        }
        return count
    }

    /// Intent (PLS-569 piece 3, the captain's ask "introduce profile to edit their name and photos"): a photo set on the server (as from another
    /// device) shows on Profile and in Settings in place of initials, a teammate's photo shows where their initials were, and Remove photo
    /// takes it back to initials on the server too. The picture is drawn into the avatar: its middle is the photo's colour, not initials.
    func testAPhotoShowsInPlaceOfInitialsAndRemovingItGoesBackToInitials() {
        let leadID = "ui-lead-\(UUID().uuidString.prefix(8))"
        let lea = signInThroughAPI(leadID, name: "Lea Leader")
        let church = makeChurch(for: lea)
        let memberID = "ui-member-\(UUID().uuidString.prefix(8))"
        let member = signInThroughAPI(memberID, name: "Daniel Bakker")
        defer {
            _ = api("DELETE", "me", token: member.token)
            _ = api("DELETE", "me", token: lea.token)
        }
        _ = api("PATCH", "me", token: member.token, body: ["ageConfirmed16": true])
        XCTAssertEqual(api("POST", "invites/\(church.code)/accept", token: member.token).0, 200, "the member joins the church")
        XCTAssertEqual(putPhoto(solidJPEG(.red), token: lea.token), 200, "Lea's photo is red")
        XCTAssertEqual(putPhoto(solidJPEG(.blue), token: member.token), 200, "Daniel's own photo is blue")
        let tonight = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: .now)!
        let (_, made) = api("POST", "churches/\(church.id)/sundays", token: lea.token, body: ["teamID": church.teamID, "serviceAt": ISO8601DateFormatter().string(from: tonight)])
        let sundayID = made?["id"] as? String ?? ""
        _ = api("PUT", "churches/\(church.id)/sundays/\(sundayID)/roles", token: lea.token, body: ["roles": [["userID": lea.userID, "roleName": "Leader"], ["userID": member.userID, "roleName": "Keys"]]])
        XCTAssertEqual(api("POST", "churches/\(church.id)/sundays/\(sundayID)/publish", token: lea.token).0, 200)

        let app = launch(memberID, name: "Daniel Bakker")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.navigationBars["This Sunday"].waitForExistence(timeout: 20))
        pull(app)
        XCTAssertTrue(app.staticTexts["You're scheduled this Sunday"].waitForExistence(timeout: 40))

        // Lea's photo replaces her initials where the date's team shows.
        let leasAvatar = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Lea Leader'")).firstMatch
        XCTAssertTrue(leasAvatar.waitForExistence(timeout: 20), "Lea is on the date's team")
        let red = NSPredicate { _, _ in self.pixels(app, red: true) > 1500 }
        wait(for: [XCTNSPredicateExpectation(predicate: red, object: nil)], timeout: 30)
        shoot(app, "photo-teammate-on-the-date")

        // Daniel's own photo, from the account, shows on Profile with Remove photo beside it.
        app.buttons["Settings, Daniel Bakker"].tap()
        app.buttons["settings-profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10))
        let mine = app.descendants(matching: .any)["profile-avatar"].firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["remove-profile-photo"].waitForExistence(timeout: 10), "a photo is set, so Remove photo shows")
        XCTAssertTrue(app.buttons["choose-profile-photo"].label.contains("Change"), "Choose photo reads Change photo while one is set")
        let blue = NSPredicate { _, _ in self.pixels(app, red: false) > 5000 }
        wait(for: [XCTNSPredicateExpectation(predicate: blue, object: nil)], timeout: 30)
        shoot(app, "photo-profile-with-photo")

        // Remove photo: initials again here, and the server holds none.
        app.buttons["remove-profile-photo"].tap()
        XCTAssertTrue(app.buttons["remove-profile-photo"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["choose-profile-photo"].label.contains("Choose"))
        var request = URLRequest(url: server.appendingPathComponent("me/photo"), timeoutInterval: 20)
        request.setValue("Bearer \(member.token)", forHTTPHeaderField: "Authorization")
        let done = DispatchSemaphore(value: 0)
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in status = (response as? HTTPURLResponse)?.statusCode ?? 0; done.signal() }.resume()
        done.wait()
        XCTAssertEqual(status, 404, "the server has no photo for Daniel now")
        shoot(app, "photo-profile-removed")
    }

    /// "Sunday 15 November", as the Schedule writes a date.
    private static func longDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEEE d MMMM"
        return f.string(from: date)
    }
}

/// The 6-character code as the design shows it, for comparing with what the field says.
private enum InviteShape {
    static func format(_ code: String) -> String { String(code.prefix(3)) + "-" + String(code.dropFirst(3)) }
}
