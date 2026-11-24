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

    func testASongSitsUnderItsFirstLetterIgnoringQuotesAndAccents() {
        XCTAssertEqual(LibraryHome.letter(of: "Amazing Grace"), "A")
        XCTAssertEqual(LibraryHome.letter(of: "“Holy, Holy, Holy”"), "H")
        XCTAssertEqual(LibraryHome.letter(of: "Élan"), "E")
        XCTAssertEqual(LibraryHome.letter(of: "10,000 Reasons"), "#")
        XCTAssertEqual(LibraryHome.letter(of: ""), "#")
    }

    func testAToZSectionsAreInLetterOrderAndTheNumberGroupComesLast() {
        let songs = [song("1", "10,000 Reasons"), song("2", "Great Is Thy Faithfulness"), song("3", "Be Thou My Vision"), song("4", "‘Tis So Sweet"), song("5", "Amazing Grace")]
        let sections = LibraryHome.sections(LibraryHome.alphabetical(songs))
        XCTAssertEqual(sections.map(\.letter), ["A", "B", "G", "T", "#"])
        XCTAssertEqual(sections.first { $0.letter == "T" }?.songs.map(\.id), ["4"], "a leading quote does not take a song out of its letter")
    }

    func testAToZOrdersNumbersInTitlesTheWayPeopleRead() {
        let titles = LibraryHome.alphabetical([song("1", "Psalm 100"), song("2", "Psalm 9"), song("3", "Psalm 23")]).map(\.song.title)
        XCTAssertEqual(titles, ["Psalm 9", "Psalm 23", "Psalm 100"])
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

    func testASongSavedWithoutADateStillOpensAndANewOneIsStamped() throws {
        var song = SampleChurch.allStarters[0]
        song.addedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let json = try JSONEncoder().encode(song)
        XCTAssertEqual(try JSONDecoder().decode(Song.self, from: json).addedAt, song.addedAt)
        let old = String(decoding: json, as: UTF8.self).replacingOccurrences(of: #","addedAt":[0-9.]+"#, with: "", options: .regularExpression)
        XCTAssertNil(try JSONDecoder().decode(Song.self, from: Data(old.utf8)).addedAt)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ChurchStore(directory: dir, reset: true)
        var typed = SampleChurch.allStarters[0]
        typed.id = "typed-new"; typed.starter = false
        XCTAssertTrue(store.add(typed))
        XCTAssertNotNil(store.state.customSongs.first { $0.id == "typed-new" }?.addedAt)
    }

    func testLibrariesAreListedGroupsThenMineThenTheSongbookAndTwoGroupsOpenOnTheHome() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ChurchStore(directory: dir, reset: true)
        store.seedTwoGroups()
        let kinds = store.libraryEntries.map(\.kind)
        XCTAssertEqual(kinds.count, store.groups.count + 1 + (store.showStarterSongs ? 1 : 0))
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

    func testTheSwitchIsOffUntilTheOwnerTurnsItOn() {
        XCTAssertEqual(LibraryHome.switchKey, "library-home")
        XCTAssertFalse(LibraryHome.releaseEnabled, "signed-out people see today's Library until a release turns the build switch on")
    }
}
