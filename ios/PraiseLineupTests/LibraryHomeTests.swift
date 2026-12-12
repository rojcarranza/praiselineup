import XCTest
@testable import PraiseLineup

/// Intent (PLS-765, the approved plan from PLS-764): Library opens on the person's libraries with one search across them, behind a switch
/// that stays off until the owner turns it on. A to Z puts songs under their first letter, Recently added lists the newest first, the
/// shelf keeps the charts opened last, and a person in one group opens straight on that group.
@MainActor
final class LibraryHomeTests: XCTestCase {
    private func song(_ id: String, _ title: String, added: Date? = nil) -> LibrarySong {
        var s = SampleChurch.allStarters[0]
        s.id = id; s.title = title; s.addedAt = added
        return LibrarySong(song: s, owner: .mine, groupID: nil)
    }

    /// A to Z as a library lists it.
    private func aToZ(_ songs: [LibrarySong]) -> [LibrarySong] {
        LibraryModel(songs: songs, chips: ["All"]) { _, _ in true }.rows(in: "All", query: "", picked: [], alphabetical: true)
    }

    func testASongSitsUnderItsFirstLetterIgnoringQuotesAndAccents() {
        XCTAssertEqual(LibraryHome.letter(of: "Amazing Grace"), "A")
        XCTAssertEqual(LibraryHome.letter(of: "“Holy, Holy, Holy”"), "H")
        XCTAssertEqual(LibraryHome.letter(of: "Élan"), "E")
        XCTAssertEqual(LibraryHome.letter(of: "10,000 Reasons"), "#")
        XCTAssertEqual(LibraryHome.letter(of: ""), "#")
    }

    func testAToZSectionsAreInLetterOrderAndTheNumberGroupComesLast() {
        let songs = [song("1", "10,000 Reasons"), song("2", "Great Is Thy Faithfulness"), song("3", "Be Thou My Vision"), song("4", "‘Tis So Sweet"), song("5", "Amazing Grace")]
        let sections = LibraryHome.sections(aToZ(songs))
        XCTAssertEqual(sections.map(\.letter), ["A", "B", "G", "T", "#"])
        XCTAssertEqual(sections.first { $0.letter == "T" }?.songs.map(\.id), ["4"], "a leading quote does not take a song out of its letter")
    }

    func testEverySongUnderTheNumberGroupStaysInOneSectionWhenTheySortApart() {
        let songs = [song("1", "10,000 Reasons"), song("2", "Amazing Grace"), song("3", "Святый Боже")]
        let sections = LibraryHome.sections(aToZ(songs))
        XCTAssertEqual(sections.map(\.letter), ["A", "#"])
        XCTAssertEqual(Set(sections.last?.songs.map(\.id) ?? []), ["1", "3"], "a number title and a non-Latin title both stay in A to Z")
    }

    func testAToZOrdersNumbersInTitlesTheWayPeopleRead() {
        let titles = aToZ([song("1", "Psalm 100"), song("2", "Psalm 9"), song("3", "Psalm 23")]).map(\.song.title)
        XCTAssertEqual(titles, ["Psalm 9", "Psalm 23", "Psalm 100"])
    }

    func testASearchKeepsTheLibrarysAToZOrder() {
        let model = LibraryModel(songs: [song("1", "Psalm 100"), song("2", "Amazing Grace"), song("3", "Psalm 9")], chips: ["All"]) { _, _ in true }
        XCTAssertEqual(model.rows(in: "All", query: "psalm", picked: [], alphabetical: true).map(\.song.title), ["Psalm 9", "Psalm 100"])
        XCTAssertEqual(model.rows(in: "All", query: "psalm", picked: []).map(\.song.title), ["Psalm 100", "Psalm 9"], "without A to Z a tab keeps the store's order")
        XCTAssertEqual(model.count(in: "All"), 3)
        XCTAssertEqual(model.song(id: "3")?.song.title, "Psalm 9")
        XCTAssertNil(model.song(id: "gone"))
    }

    func testRecentlyAddedListsNewestFirstAndSongsWithoutADateComeAfter() {
        let day = { (n: Int) in Date(timeIntervalSince1970: 1_700_000_000 + Double(n) * 86_400) }
        let songs = [song("old", "Old", added: day(1)), song("none-a", "None A"), song("new", "New", added: day(9)), song("none-b", "None B"), song("mid", "Mid", added: day(5))]
        XCTAssertEqual(LibraryHome.recentlyAdded(songs).map(\.id), ["new", "mid", "old", "none-b", "none-a"])
    }

    func testRecentlyOpenedMovesAChartToTheFrontAndKeepsTen() {
        var list: [String] = []
        for i in 0..<12 { list = LibraryHome.recording("s\(i)", in: list) }
        XCTAssertEqual(list.count, LibraryHome.recentLimit)
        XCTAssertEqual(list.first, "s11")
        XCTAssertEqual(LibraryHome.recording("s5", in: list).prefix(3), ["s5", "s11", "s10"])
        XCTAssertEqual(LibraryHome.recording("s5", in: list).filter { $0 == "s5" }.count, 1, "a chart opened again is listed once")
    }

    func testRecentlyOpenedIsKeptOnThisDeviceAndComesBack() {
        let defaults = UserDefaults(suiteName: "pl-recently-\(UUID().uuidString)")!
        let first = RecentlyOpened(defaults: defaults)
        first.opened("a"); first.opened("b")
        XCTAssertEqual(RecentlyOpened(defaults: defaults).ids, ["b", "a"])
    }

    // Intent (the privacy page's "Start over erases everything on this device"): erasing this device forgets the charts opened last, so a
    // starter song opened before Start over is not listed after it.
    func testErasingThisDeviceForgetsTheChartsOpenedLast() {
        let suite = "pl-recently-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let recent = RecentlyOpened(defaults: defaults)
        recent.opened("mighty-fortress"); recent.opened("all-hail")
        recent.forgetAll()
        XCTAssertEqual(recent.ids, [], "the list on screen still names the charts")
        XCTAssertEqual(RecentlyOpened(defaults: defaults).ids, [], "the charts opened last come back on the next launch")
    }

    func testASongSavedWithoutADateStillOpensAndANewOneIsStamped() throws {
        var song = SampleChurch.allStarters[0]
        song.addedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let json = try JSONEncoder().encode(song)
        XCTAssertEqual(try JSONDecoder().decode(Song.self, from: json).addedAt, song.addedAt)
        // The key comes out of the parsed object, not the text: JSONEncoder writes the keys in a different order from one encoding to the
        // next, and a text pattern that expects a comma before the key removes nothing when the key comes first.
        var saved = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        XCTAssertNotNil(saved.removeValue(forKey: "addedAt"), "a song with a date is saved with it")
        let old = try JSONSerialization.data(withJSONObject: saved)
        XCTAssertNil(try JSONDecoder().decode(Song.self, from: old).addedAt)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ChurchStore(directory: dir, reset: true)
        var typed = SampleChurch.allStarters[0]
        typed.id = "typed-new"; typed.starter = false
        XCTAssertTrue(store.add(typed))
        let added = try XCTUnwrap(store.state.customSongs.first { $0.id == "typed-new" }?.addedAt)

        // An edit is saved as a song built without a date (Edit song, a restored revision); the song keeps the day it was added.
        var edited = typed
        edited.title = "Fixed typo"; edited.addedAt = nil
        store.saveEdited(edited)
        XCTAssertEqual(store.state.customSongs.first { $0.id == "typed-new" }?.addedAt, added, "an edit keeps the song's place in Recently added")
    }

    func testLibrariesAreListedGroupsThenMineThenTheSongbookAndTwoGroupsOpenOnTheHome() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ChurchStore(directory: dir, reset: true)
        store.seedTwoGroups()
        let kinds = store.libraryEntries.map(\.kind)
        XCTAssertEqual(kinds.count, store.groups.count + 1 + 1, "the Songbook is always listed to browse (PLS-923)")
        XCTAssertEqual(kinds.prefix(store.groups.count).compactMap { if case .group(let id) = $0 { id } else { nil } }.count, store.groups.count)
        XCTAssertEqual(kinds[store.groups.count], .mine, "Mine follows the groups even before the person has a song of their own")
        XCTAssertEqual(store.libraryStart, .home)
    }

    func testPlayingAloneOpensOnMineAndOneGroupOpensOnThatGroup() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let alone = ChurchStore(directory: dir, reset: true)
        alone.startJustMe()
        XCTAssertEqual(alone.libraryStart, .library("Mine"))
        XCTAssertEqual(alone.libraryEntries.first?.kind, .mine)

        let church = ChurchStore(directory: dir.appendingPathExtension("church"), reset: true)
        defer { try? FileManager.default.removeItem(at: dir.appendingPathExtension("church")) }
        guard case .library(let chip) = church.libraryStart else { return XCTFail("one group opens on its own library") }
        XCTAssertEqual(church.libraryEntries.first { $0.id == chip }?.groupID, church.account?.church?.id)
    }

    /// The rule of TECH-SPEC section 13: off until the owner turns the switch on; a group's own setting beats the global one; a signed-out
    /// person follows the build-time switch.
    func testTheSwitchIsOffUntilTheOwnerTurnsItOnAndTheOpenGroupsOwnSettingWins() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        let suite = "pl-home-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let groupsDir = dir.appendingPathExtension("groups")
        defer { [dir, groupsDir].forEach { try? FileManager.default.removeItem(at: $0) }; defaults.removePersistentDomain(forName: suite) }
        StubServer.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        // The group open in Library, apart from the store the sign-in writes to.
        let store = ChurchStore(directory: groupsDir, reset: true)
        store.seedTwoGroups()
        let group = try XCTUnwrap(store.account?.church?.id)
        let account = AccountModel(store: ChurchStore(directory: dir, reset: true), storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        let status = AppStatusModel(account: account, defaults: defaults)
        XCTAssertFalse(LibraryHome.isOn(status: status, account: account, store: store), "signed out, today's Library shows until a release turns it on")

        let user = #"{"ageConfirmed16":true,"displayName":"Roj","id":"3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"}"#
        func answer(global: Bool?, own: Bool?) -> String {
            let flags = global.map { #"[{"key":"library-home","enabled":\#($0)}]"# } ?? "[]"
            let groupFlags = own.map { #"[{"key":"library-home","churchID":"\#(group.uuidString)","enabled":\#($0)}]"# } ?? "[]"
            return #"{"announcements":[],"maintenanceMessage":null,"minimumAppVersion":"1.0","flags":\#(flags),"groupFlags":\#(groupFlags)}"#
        }
        StubServer.routes = ["POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#), "GET churches": (200, "[]"), "GET app-status": (200, answer(global: nil, own: nil))]
        await account.signInForTest(id: "roj", name: "Roj")
        await status.refresh()
        XCTAssertFalse(LibraryHome.isOn(status: status, account: account, store: store), "off while the owner has made no switch")

        StubServer.routes["GET app-status"] = (200, answer(global: nil, own: true))
        await status.refresh()
        XCTAssertTrue(LibraryHome.isOn(status: status, account: account, store: store), "on for the group the owner turned it on for")

        StubServer.routes["GET app-status"] = (200, answer(global: true, own: false))
        await status.refresh()
        XCTAssertFalse(LibraryHome.isOn(status: status, account: account, store: store), "the open group's own setting beats the global one")

        StubServer.routes["GET app-status"] = (200, answer(global: true, own: nil))
        await status.refresh()
        XCTAssertTrue(LibraryHome.isOn(status: status, account: account, store: store), "a group with no setting of its own follows the global switch")
    }
}
