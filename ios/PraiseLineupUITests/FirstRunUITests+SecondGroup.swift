import XCTest

/// Intent (docs/PRD.md journey 12 and issue #1458: "A person in exactly one church or band can start a group, or join one with a code, from
/// inside the app"): from the page of the one group they are in, a church's member joins a band with its code, and a band's member starts
/// a church; each then finds both groups in Groups. Against the local server, as the rest of FirstRunUITests.
extension FirstRunUITests {
    /// Signs in on Welcome as someone who is already in one group, and opens that group's page from Groups.
    private func openOnlyGroup(_ id: String, name: String, home: String, title: String) -> XCUIApplication {
        let app = launch(id, name: name)
        app.buttons["welcome-sign-in"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.navigationBars[home].appears(within: 20), "one group's own first page opens")
        app.section("Groups").tap()
        XCTAssertTrue(app.navigationBars[title].appears(within: 10), "with one group, Groups opens that group's page")
        return app
    }

    private func groupRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'group-' AND label CONTAINS %@", name)).firstMatch
    }

    private func finish(_ app: XCUIApplication, closing last: XCUIElement, seesBoth names: [String], as shot: String) {
        // The tabs come up under the page that is closing, so they are tapped once its button has gone.
        XCTAssertTrue(last.waitForNonExistence(timeout: 20), "the last step closes")
        XCTAssertTrue(app.section("Groups").appears(within: 20))
        app.section("Groups").tap()
        for name in names { XCTAssertTrue(groupRow(name, in: app).appears(within: 20), "Groups lists \(name)") }
        shoot(app, shot)
    }

    func testAChurchMemberJoinsABandWithACodeFromTheChurchsPage() {
        let sam = signInThroughAPI("ui-band-\(UUID().uuidString.prefix(8))", name: "Sam Mulder")
        defer { XCTAssertEqual(api("DELETE", "me", token: sam.token).0, 204) }
        let band = makeBand(for: sam, named: "The Wanderers")
        let ruthID = "ui-second-\(UUID().uuidString.prefix(8))"
        let ruth = signInThroughAPI(ruthID, name: "Ruth Jansen")
        defer { XCTAssertEqual(api("DELETE", "me", token: ruth.token).0, 204) }
        XCTAssertFalse(makeChurch(for: ruth, named: "Riverside Church").id.isEmpty)

        let app = openOnlyGroup(ruthID, name: "Ruth Jansen", home: "This Sunday", title: "Sunday band")
        shoot(app, "church-page")
        let more = app.buttons["start-or-join-group"]
        XCTAssertTrue(more.appears(within: 5), "the church's page offers Start or join a group")
        more.tap()
        app.buttons["Join with a code"].tap()
        let field = app.textFields["invite-code"]
        XCTAssertTrue(field.appears(within: 5))
        field.tap()
        field.typeText(band.code.lowercased())
        XCTAssertTrue(app.words("The Wanderers").firstMatch.appears(within: 20), "the code's band shows once looked up")
        shoot(app, "church-join-code")
        app.buttons["I am 16 or older"].tap()
        app.buttons["Join"].tap()
        finish(app, closing: app.buttons["Join"], seesBoth: ["Riverside Church", "The Wanderers"], as: "church-then-both")
    }

    func testABandMemberStartsAChurchFromTheBandsPage() {
        let samID = "ui-second-\(UUID().uuidString.prefix(8))"
        let sam = signInThroughAPI(samID, name: "Sam Mulder")
        defer { XCTAssertEqual(api("DELETE", "me", token: sam.token).0, 204) }
        XCTAssertFalse(makeBand(for: sam, named: "The Wanderers").id.isEmpty)

        let app = openOnlyGroup(samID, name: "Sam Mulder", home: "Next gig", title: "The Wanderers")
        shoot(app, "band-page")
        let more = app.buttons["start-or-join-group"]
        XCTAssertTrue(more.appears(within: 5), "the band's page offers Start or join a group")
        more.tap()
        app.buttons["Start a group"].tap()
        XCTAssertTrue(app.buttons["start-group-church"].appears(within: 5))
        app.buttons["start-group-church"].tap()
        XCTAssertTrue(app.staticTexts["Create a church"].appears(within: 5))
        for (field, text) in [("church-name", "Riverside Church"), ("church-country", "Netherlands")] {
            let box = app.textFields[field]
            box.tap()
            if let old = box.value as? String { box.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
            box.typeText(text)
        }
        app.staticTexts["Create a church"].tap()
        app.buttons["I am 16 or older"].tap()
        app.buttons["Create church"].tap()
        XCTAssertTrue(app.staticTexts["Invite your team"].appears(within: 20), "the new church shows its invite")
        app.buttons["Done"].tap()
        finish(app, closing: app.buttons["Done"], seesBoth: ["The Wanderers", "Riverside Church"], as: "band-then-both")
    }
}
