import XCTest

/// Practice days on a phone that goes from one person to another, against the local server as the rest of `FirstRunUITests`.
extension FirstRunUITests {
    /// Intent (issue #1521, PRD 6.6 rule 4: practice days are never shown to a band, a church or its leader): Ben practises today and signs
    /// out keeping his songs, and Anna, who signs in next on the same phone, sees none of his days. Each has the songbook on and one of its
    /// songs marked Learning, so Today's practice shows with no date planned. That Ben's days are there when he comes back himself is
    /// `SessionTests`' to check.
    func testTheNextPersonOnAPhoneSeesNoneOfTheLastPersonsPracticeDays() {
        let people = ["Ben Mulder", "Anna Visser"].map { name in
            let id = "ui-handover-\(UUID().uuidString.prefix(8))"
            let person = signInThroughAPI(id, name: name)
            _ = makeChurch(for: person)
            let (_, saved) = api("PATCH", "me", token: person.token, body: ["showStarterSongs": true])
            XCTAssertEqual(saved?["showStarterSongs"] as? Bool, true, "\(name)'s songbook is on")
            let (status, _) = api("PUT", "me/starter-prefs/mighty-fortress", token: person.token, body: ["progress": "learning"])
            XCTAssertEqual(status, 200, "\(name)'s mark is saved")
            return (id: id, name: name, token: person.token)
        }
        defer { for person in people { _ = api("DELETE", "me", token: person.token) } }
        let (ben, anna) = (people[0], people[1])

        var app = launch(ben.id, name: ben.name, extra: ["-plState", "played=mighty-fortress"])
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        assertPracticeWeek(app, "1 of 3 days this week", "Ben practised today", picture: "handover-1-ben")
        signOutKeepingSongs(app, name: ben.name)

        // The test sign-in is a launch argument, so another person needs another launch, on what the first one left on the phone.
        app = launch(
            LaunchScenario(server: server, arguments: ["-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", anna.id, "-plTestName", anna.name]))
        XCTAssertTrue(app.buttons["I have an invite code"].appears(within: 20), "Ben signed out, so Welcome shows")
        app.buttons["I have an invite code"].tap()
        app.signInFromInviteCode()
        XCTAssertTrue(app.buttons["Settings, \(anna.name)"].appears(within: 20), "Anna is signed in")
        assertPracticeWeek(app, "0 of 3 days this week", "Ben's practice day is not Anna's", picture: "handover-2-anna")
    }

    private func assertPracticeWeek(
        _ app: XCUIApplication, _ words: String, _ message: String, picture: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let count = app.descendants(matching: .any)["practice-week-count"].firstMatch
        XCTAssertTrue(count.appears(within: 40), "Today's practice shows", file: file, line: line)
        // Scrolled only for a picture: the count reads the same under the tab bar, and `reveal` costs seconds.
        if ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] != nil {
            app.reveal(count, file: file, line: line)
            shoot(app, picture)
        }
        XCTAssertEqual(count.label, words, message, file: file, line: line)
    }

    private func signOutKeepingSongs(_ app: XCUIApplication, name: String, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["Settings, \(name)"].tap()
        let signOut = app.buttons["sign-out"]
        XCTAssertTrue(signOut.appears(within: 10), "Settings opened", file: file, line: line)
        app.reveal(signOut, file: file, line: line)
        signOut.tap()
        let keep = app.buttons.matching(identifier: "sign-out-keep").firstMatch
        XCTAssertTrue(keep.appears(within: 5), "Sign out asks what stays", file: file, line: line)
        keep.tap()
        XCTAssertTrue(app.buttons["I have an invite code"].appears(within: 20), "signed out, Welcome shows", file: file, line: line)
    }
}
