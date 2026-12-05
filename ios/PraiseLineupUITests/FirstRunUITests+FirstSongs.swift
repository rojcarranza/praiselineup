import XCTest

/// Intent (PLS-923, the captain's answer "Everyone new, bands and church teams too"): with the first-songs switch on, a band's leader picks
/// Songbook songs into the band's library, and each becomes the band's own song on the server, from Getting started's Add your songs and
/// from the Library's Add song. Against the local server, as the rest of FirstRunUITests.
extension FirstRunUITests {
    /// The server's answer to a list request, its rows as dictionaries.
    private func apiRows(_ path: String, token: String) -> [[String: Any]] {
        let server = URL(string: ProcessInfo.processInfo.environment["PL_FIRSTRUN_SERVER"] ?? "")!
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

    /// Waits until the server lists every one of `titles` among the band's songs (the app sends them on its next round), and answers
    /// what it lists.
    private func serverSongTitles(of church: String, token: String, holding titles: Set<String>) -> Set<String> {
        var seen: Set<String> = []
        let held = NSPredicate { _, _ in
            seen = Set(self.apiRows("churches/\(church)/songs", token: token).compactMap { $0["title"] as? String })
            return titles.isSubset(of: seen)
        }
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: held, object: nil)], timeout: 40)
        return seen
    }

    /// Searches the picker for `query` and answers the row of the song `id`.
    private func pickerRow(_ app: XCUIApplication, _ query: String, id: String) -> XCUIElement {
        let field = app.textFields["Title, writer or key"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the picker has its search")
        field.tap()
        if let typed = field.value as? String, !typed.isEmpty, typed != "Title, writer or key" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count))
        }
        field.typeText(query)
        let row = app.buttons["songbook-pick-\(id)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the picker lists \(id)")
        return row
    }

    func testABandLeadersSongbookPicksBecomeTheBandsOwnSongs() throws {
        let id = "ui-first-songs-\(UUID().uuidString.prefix(8))"
        let app = launch(id, name: "Sam Mulder", extra: ["-plFirstSongs"])
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["choice-band"].waitForExistence(timeout: 5))
        app.buttons["choice-band"].tap()
        XCTAssertTrue(app.staticTexts["Start your band"].waitForExistence(timeout: 5))
        for (field, text) in [("band-name", "The Wanderers"), ("band-part", "Drums")] {
            let f = app.textFields[field]
            f.tap()
            f.typeText(text)
        }
        app.staticTexts["Start your band"].tap()
        app.buttons["I am 16 or older"].tap()
        app.buttons["Sign in and start"].tap()
        app.chooseSignIn()
        XCTAssertTrue(app.staticTexts["Invite your band"].waitForExistence(timeout: 20))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Next gig"].waitForExistence(timeout: 10))

        let leader = signInThroughAPI(id, name: "Sam Mulder")
        let me = api("GET", "me", token: leader.token).1
        let churches = (me?["churches"] as? [[String: Any]]) ?? apiRows("churches", token: leader.token)
        let first = churches.first
        let church = try XCTUnwrap((first?["id"] as? String) ?? ((first?["church"] as? [String: Any])?["id"] as? String), "the server holds the band")

        // Getting started's Add your songs: Pick from the Songbook, two songs, into the band.
        let pick = app.buttons["guide-pick-songbook"]
        for _ in 0..<4 where !pick.isHittable { app.swipeUp() }
        XCTAssertTrue(pick.waitForExistence(timeout: 5), "Add your songs offers the Songbook")
        let before = app.staticTexts["guide-count"].label
        pick.tap()
        XCTAssertTrue(app.staticTexts["songbook-picker-group"].waitForExistence(timeout: 10), "the picker says the songs go to the band")
        XCTAssertTrue(app.staticTexts["songbook-picker-group"].label.contains("The Wanderers"))
        pickerRow(app, "Mighty Fortress", id: "mighty-fortress").tap()
        pickerRow(app, "All Hail", id: "all-hail").tap()
        XCTAssertEqual(app.buttons["songbook-picker-add"].label, "Add 2 songs to The Wanderers")
        shoot(app, "first-songs-band-picker")
        app.buttons["songbook-picker-add"].tap()
        XCTAssertTrue(app.buttons["guide-addSongs"].waitForExistence(timeout: 10), "Add your songs is a done row now")
        XCTAssertEqual(app.buttons["guide-addSongs"].value as? String, "Done")
        XCTAssertNotEqual(app.staticTexts["guide-count"].label, before, "the step ticks")
        shoot(app, "first-songs-band-guide")
        let guideSongs: Set = ["A Mighty Fortress Is Our God", "All Hail the Power of Jesus' Name"]
        let afterGuide = serverSongTitles(of: church, token: leader.token, holding: guideSongs)
        XCTAssertTrue(guideSongs.isSubset(of: afterGuide), "the band's songs reach the server: \(afterGuide.sorted())")

        // The Library's Add song, as the leader of this one band: its Pick from the Songbook adds to the band too.
        app.section("Library").tap()
        let add = app.buttons["Add song"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let songbookRow = app.buttons["add-song-songbook"]
        XCTAssertTrue(songbookRow.waitForExistence(timeout: 5), "Add song offers the Songbook")
        songbookRow.tap()
        XCTAssertTrue(app.staticTexts["songbook-picker-group"].waitForExistence(timeout: 10), "the picker says the songs go to the band")
        let held = pickerRow(app, "Mighty Fortress", id: "mighty-fortress")
        XCTAssertEqual(held.value as? String, "In the library", "a song the band holds reads In the library")
        pickerRow(app, "Abide", id: "abide").tap()
        XCTAssertEqual(app.buttons["songbook-picker-add"].label, "Add 1 song to The Wanderers")
        shoot(app, "first-songs-band-library-picker")
        app.buttons["songbook-picker-add"].tap()
        let all = guideSongs.union(["Abide with Me"])
        let afterLibrary = serverSongTitles(of: church, token: leader.token, holding: all)
        XCTAssertTrue(all.isSubset(of: afterLibrary), "the Library's pick reaches the server as the band's song: \(afterLibrary.sorted())")

        app.terminate()
        XCTAssertEqual(api("DELETE", "me", token: leader.token).0, 204)
    }
}
