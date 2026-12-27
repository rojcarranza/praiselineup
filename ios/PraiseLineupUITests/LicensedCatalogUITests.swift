// the licensed catalog (the owner adds a song to it in Owner admin from a pasted chart, a church whose
// `licensed-catalog` switch is on lists it under Catalog in Library with who licensed it and until when under the
// chart, and ending its licence takes it out of Library; after the switch goes off for a church, a new phone still
// plays a date's catalog song and its Library offers no catalog; an app older than the switch's minimum version offers
// no catalog either; holding Catalog gives it an icon and colour the account keeps, and its original look back; run like
// `OwnerAdminUITests`, against a server that has the catalog routes; `LicensedCatalogUITests`)

import XCTest

/// Intent (PLS-310, the owner's choice "Build it now off, shape guessed before terms"): only the owner fills the licensed catalog, from
/// Owner admin; once the `licensed-catalog` switch is on for a church, its Library lists the catalog as a library of its own, with who
/// licensed each song and until when under the chart; when the owner ends a song's licence, the song leaves the church's Library.
/// Intent (PLS-731, decided from PLS-310's rule that a date which already plays a catalog song keeps it): after the switch goes off for
/// a church, a new phone, or the app installed again, still plays a date's catalog song, and its Library offers no catalog.
/// A real server named by PL_FIRSTRUN_SERVER (ios/Tools/with_local_server.sh) that was started with OWNER_APPLE_USER_ID set to
/// test:PL_OWNER_ID (TEST_RUNNER_PL_OWNER_ID to xcodebuild); skipped without them. The test makes its own account, church, catalog songs
/// and switch, and deletes them again. PL_SHOTS_DIR, when set, gets a picture of each state.
final class LicensedCatalogUITests: UITestCase {
    private var server: URL!
    private var cleanup: [() -> Void] = []

    override func tearDown() {
        MainActor.assumeIsolated { for step in cleanup.reversed() { step() } }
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
        nonisolated(unsafe) var out: (Int, Any?) = (0, nil)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            out = ((response as? HTTPURLResponse)?.statusCode ?? 0, data.flatMap { try? JSONSerialization.jsonObject(with: $0) })
            done.signal()
        }.resume()
        done.wait()
        return out
    }

    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    // MARK: The app

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Library opens on the church's own library, whose back button goes to Library's home, where Mine is always listed.
    private func libraryShows(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        app.buttons["library-back"].appears(within: timeout) || app.descendants(matching: .any)["library-Mine"].exists
    }

    private func openLibrary(_ app: XCUIApplication) {
        if isPad {
            let row = app.section("Library")
            XCTAssertTrue(row.appears(within: 10), "the sidebar offers the Library")
            row.tap()
        } else {
            for _ in 0..<4 where !app.tabBars.buttons["Library"].isHittable { app.navigationBars.buttons.firstMatch.tap() }
            app.tabBars.buttons["Library"].tap()
            for _ in 0..<4 where !libraryShows(app, timeout: 2) { app.navigationBars.buttons.firstMatch.tap() }
        }
        XCTAssertTrue(libraryShows(app, timeout: 10), "Library is open")
    }

    /// Leaves the app and comes back, which runs a full refresh, the one that reads the catalog. Not a pull on the Library: after a pull
    /// whose refresh takes a few seconds, as on a loaded Mac, the list stays low and can later jump back up under a tap, which took the
    /// Catalog library's tap in a nightly iPad run. Nothing on screen shows this refresh, so each caller waits for what it brings.
    private func refreshInFull(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        app.activate()
    }

    private func openOwnerAdmin(_ app: XCUIApplication, name: String) {
        if isPad {
            // An iPad's sidebar opens Settings on its first page each time, so Owner admin is never still open there.
            let settings = app.section("Settings")
            XCTAssertTrue(settings.appears(within: 30), "the sidebar offers Settings")
            settings.tap()
        } else {
            for _ in 0..<4 where !app.tabBars.buttons.firstMatch.isHittable { app.navigationBars.buttons.firstMatch.tap() }
            app.tabBars.buttons.element(boundBy: 0).tap()
            // The Home tab keeps its pages, so Owner admin is still open there when the test comes back to it.
            if app.navigationBars["Owner admin"].appears(within: 3) { return }
            let settings = app.buttons["Settings, \(name)"]
            XCTAssertTrue(settings.appears(within: 30))
            settings.tap()
        }
        let row = app.buttons["owner-admin"]
        XCTAssertTrue(row.appears(within: 30), "the owner's Settings has the admin row")
        for _ in 0..<8 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navigationBars["Owner admin"].appears(within: 10))
    }

    private func scroll(to element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    }

    /// The owner's church on the server: its token and id, the id of its one song of its own (Amazing Grace) and of the one catalog song
    /// (River of Mercy, with a licence end so its credit names the date), with the switch off for everyone and on for this church, as the
    /// owner turns a switched feature on for their own church first.
    private struct OwnerGroup {
        var owner: String
        var church: String
        var graceID: String
        var riverID: String
    }

    private let ownerName = "Roj Owner"

    private func ownerChurchWithACatalogSong() throws -> OwnerGroup {
        let environment = ProcessInfo.processInfo.environment
        let address = environment["PL_FIRSTRUN_SERVER"] ?? ""
        let ownerID = environment["PL_OWNER_ID"] ?? ""
        try XCTSkipIf(
            address.isEmpty || ownerID.isEmpty,
            "PL_FIRSTRUN_SERVER and PL_OWNER_ID are not set; run this through ios/Tools/with_local_server.sh with OWNER_APPLE_USER_ID")
        server = try XCTUnwrap(URL(string: address))

        let session = api("POST", "auth/test", body: ["appleUserID": ownerID, "displayName": ownerName]).1 as? [String: Any]
        let owner = try XCTUnwrap(session?["token"] as? String)
        api("PATCH", "me", token: owner, body: ["ageConfirmed16": true])
        let church = try XCTUnwrap(
            (api("POST", "churches", token: owner, body: ["name": "New Life Church", "country": "Netherlands", "firstTeamName": "Sunday band"]).1
                as? [String: Any])?["id"] as? String)
        cleanup.append { self.api("DELETE", "me", token: owner) }
        let grace =
            api(
                "POST", "churches/\(church)/songs", token: owner,
                body: [
                    "title": "Amazing Grace", "artist": "John Newton", "writers": "John Newton", "copyright": "Public domain", "key": "G", "tempo": 72,
                    "timeSignature": "3/4",
                    "chordpro":
                        "{title: Amazing Grace}\n{key: G}\n\n{start_of_verse: Verse 1}\nA[G]mazing [G7]grace, how [C]sweet the [G]sound\n{end_of_verse}",
                ]
            ).1 as? [String: Any]
        let graceID = try XCTUnwrap(grace?["id"] as? String, "the church's own song is saved")
        XCTAssertEqual(api("PUT", "admin/flags/licensed-catalog", token: owner, body: ["enabled": false]).0, 200)
        cleanup.append { self.api("DELETE", "admin/flags/licensed-catalog", token: owner) }
        XCTAssertEqual(api("PUT", "admin/flags/licensed-catalog/churches/\(church)", token: owner, body: ["enabled": true]).0, 200)
        let (added, song) = api(
            "POST", "admin/catalog/songs", token: owner,
            body: [
                "title": "River of Mercy", "artist": "Example Writers", "writers": "Example Writers", "copyright": "© 2025 Example Music Publishing",
                "publisher": "Example Music Publishing", "key": "D", "tempo": 76, "timeSignature": "4/4",
                "chordpro": "{title: River of Mercy}\n{key: D}\n\n{start_of_verse: Verse 1}\n[D]Mercy like a [G]river [D]running [A]deep\n{end_of_verse}",
                "licensor": "Example Music Publishing", "licenceReference": "EMP-2025-114", "licensedUntil": "2027-11-01T12:00:00Z",
            ])
        XCTAssertEqual(added, 200, "the owner adds a catalog song")
        let riverID = try XCTUnwrap((song as? [String: Any])?["id"] as? String)
        cleanup.append { self.api("DELETE", "admin/catalog/songs/\(riverID)", token: owner) }
        return OwnerGroup(owner: owner, church: church, graceID: graceID, riverID: riverID)
    }

    /// The app with nothing saved, as on a new phone or after the app is installed again, signed in as the owner.
    private func launchSignedInAsTheOwner() -> XCUIApplication {
        let environment = ProcessInfo.processInfo.environment
        let app = launch(
            LaunchScenario(
                server: server,
                arguments: [
                    "-myPart", "Chords", "-smallestTextSize", "14", "-plTestSignIn", environment["PL_OWNER_ID"] ?? "",
                    "-plTestName", ownerName, "-appearance", "Light",
                ], freshRoot: true))
        let invite = app.buttons["I have an invite code"]
        XCTAssertTrue(invite.appears(within: 15))
        invite.tap()
        app.signInFromInviteCode()
        // The church's first page comes in after the sign-in sheet goes; until then an iPad shows no sidebar and no button to bring it out.
        XCTAssertTrue(app.buttons["Settings, \(ownerName)"].appears(within: 30), "the owner is signed in to their church")
        return app
    }

    func testTheOwnerFillsTheCatalogAChurchPlaysItAndEndingALicenceTakesItAway() throws {
        let setup = try ownerChurchWithACatalogSong()
        let owner = setup.owner
        let riverID = setup.riverID
        let name = ownerName
        let app = launchSignedInAsTheOwner()

        // The owner adds a second song from Owner admin, pasting its chart.
        openOwnerAdmin(app, name: name)
        let add = app.buttons["admin-catalog-add"]
        XCTAssertTrue(add.appears(within: 20), "Owner admin has the licensed catalog")
        scroll(to: add, in: app)
        XCTAssertTrue(app.staticTexts["River of Mercy"].exists, "and lists the song added before")
        shoot(app, "owner-catalog")
        add.tap()
        let chart = app.textViews["admin-catalog-chart"].exists ? app.textViews["admin-catalog-chart"] : app.textFields["admin-catalog-chart"]
        chart.tap()
        chart.typeText(
            "{title: Morning Light}\n{artist: Example Writers}\n{key: A}\n{copyright: © 2025 Example Music Publishing}\n\n[A]Morning light is [E]rising [D]over [A]me"
        )
        let licensor = app.textFields["admin-catalog-licensor"]
        licensor.tap()
        licensor.typeText("Example Music Publishing")
        XCTAssertTrue(app.staticTexts["admin-catalog-reading"].label.hasPrefix("Reads as Morning Light"), "the sheet reads the pasted chart")
        shoot(app, "owner-catalog-add")
        app.buttons["admin-catalog-save"].tap()
        XCTAssertTrue(app.staticTexts["Morning Light"].appears(within: 20), "the added song is listed")
        for item in (api("GET", "admin/catalog/songs", token: owner).1 as? [[String: Any]]) ?? [] where item["title"] as? String == "Morning Light" {
            if let id = item["id"] as? String { cleanup.append { self.api("DELETE", "admin/catalog/songs/\(id)", token: owner) } }
        }

        // The church's Library lists both in its Catalog library, each with its licence under the chart.
        openLibrary(app)
        shoot(app, "library-church")
        refreshInFull(app)
        let morning = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Morning Light")).firstMatch
        XCTAssertTrue(app.openLibrary("Catalog", timeout: 60), "the church's Library has a Catalog library")
        XCTAssertTrue(morning.appears(within: 30), "the full refresh brings the added song to the Library")
        XCTAssertTrue(app.buttons["song-\(riverID.uppercased())"].appears(within: 10), "the Catalog library lists the catalog songs")
        XCTAssertTrue(morning.exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Amazing Grace")).firstMatch.exists, "and only those")
        shoot(app, "library-catalog")
        app.buttons["song-\(riverID.uppercased())"].tap()
        let credit = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Licensed from Example Music Publishing for churches using PraiseLineup until")
        ).firstMatch
        XCTAssertTrue(credit.appears(within: 10), "the chart says who licensed it and until when")
        scroll(to: credit, in: app)
        shoot(app, "song-credit")
        // An iPad opens the chart beside the Library, with no page to go back from.
        if !isPad { app.navigationBars.buttons.firstMatch.tap() }

        // The owner ends River of Mercy's licence: it leaves the church's Library.
        openOwnerAdmin(app, name: name)
        let row = app.buttons["admin-catalog-\(riverID.uppercased())"]
        scroll(to: row, in: app)
        row.tap()
        app.buttons["admin-catalog-end"].tap()
        XCTAssertTrue(app.buttons["admin-catalog-end"].waitForNonExistence(timeout: 20), "the licence ended")
        XCTAssertTrue(app.staticTexts["No church sees the song in Library now. A setlist that holds it keeps it."].exists, "and the sheet says so")
        shoot(app, "owner-catalog-ended")
        app.buttons["Close"].firstMatch.tap()
        openLibrary(app)
        // Library's home lists the Catalog library with its count line. Opened before the refresh, while the list stands still under the tap.
        XCTAssertTrue(app.openLibrary("Catalog"), "the Library still has a Catalog library")
        app.buttons["library-back"].tap()
        refreshInFull(app)
        let river = app.buttons["song-\(riverID.uppercased())"]
        // While refreshInFull sends the app home and back no element exists, so River of Mercy's absence alone passes before the refresh
        // lands, and its id alone cannot tell this River of Mercy from another church's song of the same title. So the wait also needs the
        // Catalog library's count line on Library's home, which reads "1 song" only once the refresh took River of Mercy out. The full
        // refresh makes several requests in turn, and on a Mac loaded with other runs one look at the screen took 12 s: the wait allows a minute.
        let catalog = app.descendants(matching: .any)["library-Catalog"].firstMatch
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in catalog.exists && catalog.label.hasSuffix(", 1 song licensed for churches") }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 60), .completed, "the song whose licence ended leaves the Library")
        XCTAssertTrue(app.openLibrary("Catalog"), "the Catalog library is still there")
        XCTAssertTrue(morning.appears(within: 10), "the running one stays")
        XCTAssertFalse(river.exists, "and the ended one is gone")
        shoot(app, "library-after-end")
    }

    /// Intent (issue #1270, the approved plan: Mine, Catalog and the Songbook each wear a look, kept with the account, with their original
    /// one back): a person whose church has the Catalog gives it an icon and a colour, and takes them away again.
    func testHoldingTheCatalogGivesItALookAndItsOriginalOneBack() throws {
        let owner = try ownerChurchWithACatalogSong().owner
        func assertKept(_ look: [String: String]?, _ message: String) {
            let arrived = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let kept = (self.api("GET", "me", token: owner).1 as? [String: Any])?["libraryLooks"] as? [[String: String]]
                    return kept != nil && kept?.first { $0["library"] == "catalog" } == look
                }, object: nil)
            XCTAssertEqual(XCTWaiter().wait(for: [arrived], timeout: 40), .completed, message)
        }
        let app = launchSignedInAsTheOwner()
        openLibrary(app)
        XCTAssertTrue(app.openLibrary("Catalog", timeout: 60), "the church's Library has a Catalog library")
        app.buttons["library-back"].tap()
        let catalog = app.descendants(matching: .any)["library-Catalog"].firstMatch
        func openLook() {
            XCTAssertTrue(catalog.waitForExistence(timeout: 10))
            catalog.press(forDuration: 1.2)
            app.buttons["Icon and color"].firstMatch.tap()
            XCTAssertTrue(app.buttons["look-save"].waitForExistence(timeout: 5), "holding the Catalog opens Icon and color")
        }
        openLook()
        XCTAssertEqual(app.staticTexts["look-color-note"].label, "No other library wears this color.", "nobody picked its original colour")
        XCTAssertFalse(app.buttons["look-original"].exists, "it wears its original look already")
        shoot(app, "catalog-look-sheet")
        app.buttons["look-color-berry"].tap()
        app.buttons["look-icon-star"].tap()
        app.buttons["look-save"].tap()
        assertKept(["library": "catalog", "icon": "star", "color": "berry"], "the account keeps the Catalog's look")
        shoot(app, "catalog-look-saved")
        openLook()
        XCTAssertTrue(app.buttons["look-color-berry"].isSelected && app.buttons["look-icon-star"].isSelected, "the saved look is the one shown")
        app.buttons["look-original"].tap()
        app.buttons["look-save"].tap()
        assertKept(nil, "the account keeps no look for the Catalog any more")
        shoot(app, "catalog-look-original")
    }

    func testANewPhoneStillPlaysADatesCatalogSongAfterTheSwitchGoesOff() throws {
        let setup = try ownerChurchWithACatalogSong()
        let owner = setup.owner
        let church = setup.church
        // A date this week whose setlist plays the catalog song and the church's own song, published while the switch is on.
        let teamID = try XCTUnwrap(((api("GET", "churches/\(church)/teams", token: owner).1 as? [[String: Any]])?.first?["id"] as? String))
        let day = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 10, minute: 0, weekday: 1), matchingPolicy: .nextTime)!
        let made =
            api(
                "POST", "churches/\(church)/sundays", token: owner,
                body: ["teamID": teamID, "serviceAt": ISO8601DateFormatter().string(from: day), "title": "Sunday service"]
            ).1 as? [String: Any]
        let dateID = try XCTUnwrap(made?["id"] as? String)
        // The catalog is every church's: the server refuses to delete a song a date holds, so the date goes first (cleanup runs last to first),
        // or the song stays offered to the next test's church and its Library lists a second River of Mercy.
        cleanup.append { self.api("DELETE", "churches/\(church)/sundays/\(dateID)", token: owner) }
        XCTAssertEqual(
            api(
                "PUT", "churches/\(church)/sundays/\(dateID)/songs", token: owner,
                body: ["songs": [["songID": setup.riverID, "key": "D"], ["songID": setup.graceID, "key": "G"]]]
            ).0, 200,
            "the setlist takes the catalog song while the switch is on")
        XCTAssertEqual(api("POST", "churches/\(church)/sundays/\(dateID)/publish", token: owner).0, 200)
        // The switch goes off for the church.
        XCTAssertEqual(api("PUT", "admin/flags/licensed-catalog/churches/\(church)", token: owner, body: ["enabled": false]).0, 200)

        // The app opens on This Sunday, the church's next date.
        let app = launchSignedInAsTheOwner()
        let grace = app.buttons["song-\(setup.graceID.uppercased())"]
        let river = app.buttons["song-\(setup.riverID.uppercased())"]
        XCTAssertTrue(grace.appears(within: 40), "This Sunday's setlist plays the church's own song")
        XCTAssertTrue(river.appears(within: 20), "and the catalog song it holds, on a phone that never held it")
        XCTAssertTrue(app.staticTexts["Setlist · 2 songs"].exists, "the setlist counts both")
        shoot(app, "new-phone-date")
        river.tap()
        let credit = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Licensed from Example Music Publishing for churches using PraiseLineup until")
        ).firstMatch
        XCTAssertTrue(credit.appears(within: 10), "the chart opens, with its licence under it")
        scroll(to: credit, in: app)
        shoot(app, "new-phone-chart")
        if !isPad { app.navigationBars.buttons.firstMatch.tap() }

        openLibrary(app)
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Amazing Grace")).firstMatch.appears(within: 20),
            "Library lists the church's song")
        XCTAssertFalse(river.appears(within: 1), "nor the catalog song")
        app.buttons["library-back"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["library-Mine"].appears(within: 10), "Library's home lists the person's libraries")
        XCTAssertFalse(app.descendants(matching: .any)["library-Catalog"].appears(within: 1), "and offers no catalog while the switch is off")
        shoot(app, "new-phone-library")
    }

    /// Intent (issue #1272): "An app older than a switch's minimum version, set in Owner admin, reads that switch as off", also for a church
    /// the owner turned it on for.
    func testAnAppOlderThanTheSwitchsMinimumOffersNoCatalog() throws {
        let setup = try ownerChurchWithACatalogSong()
        let app = launchSignedInAsTheOwner()
        openLibrary(app)
        XCTAssertTrue(app.openLibrary("Catalog", timeout: 60), "with no minimum the church's Library has a Catalog library")
        app.buttons["library-back"].tap()
        let mine = app.descendants(matching: .any)["library-Mine"].firstMatch
        let catalog = app.descendants(matching: .any)["library-Catalog"].firstMatch
        XCTAssertTrue(catalog.appears(within: 10))
        shoot(app, "minimum-none")

        // No element exists while refreshInFull has the app away, so the catalog's absence counts only beside Mine, which is always listed.
        let withoutCatalog = NSPredicate { _, _ in mine.exists && !catalog.exists }
        setMinimum("99.0", token: setup.owner)
        refreshInFull(app)
        let gone = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: withoutCatalog, object: nil)], timeout: 60)
        shoot(app, "minimum-above-this-app")
        XCTAssertEqual(gone, .completed, "an app older than the minimum offers no catalog")

        setMinimum("0.1", token: setup.owner)
        refreshInFull(app)
        XCTAssertTrue(catalog.appears(within: 60), "an app the minimum allows offers it again")
        shoot(app, "minimum-below-this-app")
    }

    private func setMinimum(_ version: String, token: String) {
        let (status, _) = api("PUT", "admin/flags/licensed-catalog", token: token, body: ["enabled": false, "minAppVersion": version])
        XCTAssertEqual(status, 200, "the owner sets the minimum version \(version)")
    }
}
