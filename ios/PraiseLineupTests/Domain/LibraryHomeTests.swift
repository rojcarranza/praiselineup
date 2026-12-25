import StarterSongs
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-765, the approved plan from PLS-764): Library opens on the person's libraries with one search across them, behind a switch
/// that stays off until the owner turns it on. A to Z puts songs under their first letter, Recently added lists the newest first, the
/// shelf keeps the charts opened last, and a person in one group opens straight on that group.
@MainActor
final class LibraryHomeTests: XCTestCase {
    private func song(_ id: String, _ title: String, added: Date? = nil) -> LibrarySong {
        var s = SampleGroup.allStarters[0]
        s.id = id
        s.title = title
        s.addedAt = added
        return LibrarySong(song: s, owner: .mine, groupID: nil)
    }

    /// A to Z as a library lists it.
    private func aToZ(_ songs: [LibrarySong]) -> [LibrarySong] {
        SongsReadModel(songs: songs, chips: ["All"]) { _, _ in true }.rows(in: "All", query: "", picked: [], alphabetical: true)
    }

    func testASongSitsUnderItsFirstLetterIgnoringQuotesAndAccents() {
        XCTAssertEqual(LibraryHome.letter(of: "Amazing Grace"), "A")
        XCTAssertEqual(LibraryHome.letter(of: "“Holy, Holy, Holy”"), "H")
        XCTAssertEqual(LibraryHome.letter(of: "Élan"), "E")
        XCTAssertEqual(LibraryHome.letter(of: "10,000 Reasons"), "#")
        XCTAssertEqual(LibraryHome.letter(of: ""), "#")
    }

    func testAToZSectionsAreInLetterOrderAndTheNumberGroupComesLast() {
        let songs = [
            song("1", "10,000 Reasons"), song("2", "Great Is Thy Faithfulness"), song("3", "Be Thou My Vision"), song("4", "‘Tis So Sweet"),
            song("5", "Amazing Grace"),
        ]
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
        let model = SongsReadModel(songs: [song("1", "Psalm 100"), song("2", "Amazing Grace"), song("3", "Psalm 9")], chips: ["All"]) { _, _ in true }
        XCTAssertEqual(model.rows(in: "All", query: "psalm", picked: [], alphabetical: true).map(\.song.title), ["Psalm 9", "Psalm 100"])
        XCTAssertEqual(
            model.rows(in: "All", query: "psalm", picked: []).map(\.song.title), ["Psalm 100", "Psalm 9"], "without A to Z a tab keeps the store's order")
        XCTAssertEqual(model.count(in: "All"), 3)
        XCTAssertEqual(model.song(id: "3")?.song.title, "Psalm 9")
        XCTAssertNil(model.song(id: "gone"))
    }

    /// Intent (PLS-1152): a search across libraries counts a library's matches and keeps only the first few A to Z, the same songs `rows` finds.
    func testFirstMatchesCountEveryMatchAndKeepTheFirstFewAToZ() {
        let model = SongsReadModel(songs: [song("1", "Psalm 100"), song("2", "Amazing Grace"), song("3", "Psalm 9"), song("4", "Psalm 23")], chips: ["All"]) {
            _, _ in true
        }
        let found = model.firstMatches(in: "All", query: "psalm", limit: 2)
        XCTAssertEqual(found.count, 3)
        XCTAssertEqual(found.first.map(\.song.title), ["Psalm 9", "Psalm 23"])
        XCTAssertEqual(model.firstMatches(in: "All", query: "zzz", limit: 2).count, 0)
        XCTAssertEqual(model.firstMatches(in: "All", query: "  psalm 9 ", limit: 2).first.map(\.song.title), ["Psalm 9"], "a trimmed query")
    }

    /// Intent (PLS-1152 review): a title stored with an accent as a separate mark, as a Mac file name or Hangul is, is found by the same
    /// word typed as one character, and the other way round, in the count under a search and in the library it opens.
    func testFirstMatchesFindATitleWhateverWayItsAccentIsStored() {
        let decomposed = "Cafe\u{301}"
        let composed = "Caf\u{E9}"
        let hangul = "\u{1112}\u{1161}\u{11AB}"
        let model = SongsReadModel(songs: [song("1", decomposed), song("2", composed), song("3", "한글")], chips: ["All"]) { _, _ in true }
        for query in [composed, decomposed, "café", "CAFÉ"] {
            XCTAssertEqual(model.firstMatches(in: "All", query: query, limit: 4).count, 2, query)
            XCTAssertEqual(model.rows(in: "All", query: query, picked: []).count, 2, query)
        }
        XCTAssertEqual(model.firstMatches(in: "All", query: hangul, limit: 4).count, 1)
    }

    func testRecentlyAddedListsNewestFirstAndSongsWithoutADateComeAfter() {
        let day = { (n: Int) in Date(timeIntervalSince1970: 1_700_000_000 + Double(n) * 86_400) }
        let songs = [
            song("old", "Old", added: day(1)), song("none-a", "None A"), song("new", "New", added: day(9)), song("none-b", "None B"),
            song("mid", "Mid", added: day(5)),
        ]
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
        first.opened("a")
        first.opened("b")
        XCTAssertEqual(RecentlyOpened(defaults: defaults).ids, ["b", "a"])
    }

    // Intent (the privacy page's "Start over erases everything on this device"): erasing this device forgets the charts opened last, so a
    // starter song opened before Start over is not listed after it.
    func testErasingThisDeviceForgetsTheChartsOpenedLast() {
        let suite = "pl-recently-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let recent = RecentlyOpened(defaults: defaults)
        recent.opened("mighty-fortress")
        recent.opened("all-hail")
        recent.forgetAll()
        XCTAssertEqual(recent.ids, [], "the list on screen still names the charts")
        XCTAssertEqual(RecentlyOpened(defaults: defaults).ids, [], "the charts opened last come back on the next launch")
    }

    func testASongSavedWithoutADateStillOpensAndANewOneIsStamped() throws {
        var song = SampleGroup.allStarters[0]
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
        let store = Store(directory: dir, reset: true)
        var typed = SampleGroup.allStarters[0]
        typed.id = "typed-new"
        typed.starter = false
        XCTAssertTrue(store.add(typed))
        let added = try XCTUnwrap(store.state.customSongs.first { $0.id == "typed-new" }?.addedAt)

        // An edit is saved as a song built without a date (Edit song, a restored revision); the song keeps the day it was added.
        var edited = typed
        edited.title = "Fixed typo"
        edited.addedAt = nil
        store.saveEdited(edited)
        XCTAssertEqual(store.state.customSongs.first { $0.id == "typed-new" }?.addedAt, added, "an edit keeps the song's place in Recently added")
    }

    func testLibrariesAreListedGroupsThenMineThenTheSongbookAndTwoGroupsOpenOnTheHome() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(directory: dir, reset: true)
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
        let alone = Store(directory: dir, reset: true)
        alone.startJustMe()
        XCTAssertEqual(alone.libraryStart, .library("Mine"))
        XCTAssertEqual(alone.libraryEntries.first?.kind, .mine)

        let church = Store(directory: dir.appendingPathExtension("church"), reset: true)
        defer { try? FileManager.default.removeItem(at: dir.appendingPathExtension("church")) }
        guard case .library(let chip) = church.libraryStart else { return XCTFail("one group opens on its own library") }
        XCTAssertEqual(church.libraryEntries.first { $0.id == chip }?.groupID, church.account?.church?.id)
    }
}
