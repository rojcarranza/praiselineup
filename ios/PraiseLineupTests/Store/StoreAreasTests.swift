// What screens depend on from the store, by area, read only through the store's methods: songs and Library, dates and lineups, groups and
// members, ink and notes, practice, prefs, sync bookkeeping, and what the saved file holds for two groups.

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-1091 item 6, first half): before the store's rows are held one way for every group, each area's behaviour is pinned so the move
/// can be shown to change none of it. The store is the two-group seed (`seedTwoGroups`): New Life Church is open, The Wanderers is not.
/// Values are typed here from what the seed holds.
@MainActor
final class StoreAreasTests: XCTestCase {
    private var dir: URL!
    private let churchID = UUID(uuidString: "C0C0C0C0-4019-42AF-B2B2-5CA463ED2D9A")!
    private let bandID = UUID(uuidString: "A1B2C3D4-4019-42AF-B2B2-5CA463ED2D9A")!
    private let churchSong = "11111111-1111-1111-1111-111111111111"
    private let bandSong = "22222222-2222-2222-2222-222222222222"
    private let ownSong = "own-wayfaring"

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-areas-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func seeded() -> Store {
        let store = Store(directory: dir)
        store.seedTwoGroups()
        return store
    }

    private func relaunched() -> Store { Store(directory: dir) }

    // MARK: Songs and Library

    func testLibraryNamesTheOwnerOfEverySongOfEveryGroup() {
        let store = seeded()
        let owners = Dictionary(uniqueKeysWithValues: store.librarySongs.map { ($0.song.id, $0.owner) })
        XCTAssertEqual(owners[churchSong], .group("New Life Church"))
        XCTAssertEqual(owners[bandSong], .group("The Wanderers"))
        XCTAssertEqual(owners[ownSong], .mine)
    }

    func testOpeningAnotherGroupSwapsTheGroupsSongsAndKeepsThePersonsOwn() {
        let store = seeded()
        XCTAssertEqual(store.songs.filter { [churchSong, bandSong, ownSong].contains($0.id) }.map(\.id).sorted(), [churchSong, ownSong])
        XCTAssertNotNil(store.song(bandSong), "a song of the group that is not open is still found, so a date that plays it plays it")
        XCTAssertTrue(store.isParkedSong(bandSong))
        store.open(group: bandID)
        XCTAssertEqual(store.songs.filter { [churchSong, bandSong, ownSong].contains($0.id) }.map(\.id).sorted(), [bandSong, ownSong])
        XCTAssertTrue(store.isParkedSong(churchSong))
        XCTAssertFalse(store.isParkedSong(ownSong))
        store.open(group: churchID)
        XCTAssertEqual(store.songs.filter { [churchSong, bandSong, ownSong].contains($0.id) }.map(\.id).sorted(), [churchSong, ownSong])
    }

    func testASongAddedAsMineStaysMineInEveryGroupAndAfterARelaunch() {
        let store = seeded()
        let song = Song(id: "own-new", title: "My new song", artist: "Ruth", key: "G", time: "4/4", bpm: 80, chordPro: "[G]Hello")
        XCTAssertTrue(store.add(song))
        XCTAssertEqual(store.song("own-new")?.own, true)
        let count = store.ownSongCount
        store.open(group: bandID)
        XCTAssertEqual(store.song("own-new")?.own, true)
        XCTAssertEqual(store.ownSongCount, count)
        XCTAssertEqual(relaunched().song("own-new")?.title, "My new song")
    }

    func testRemovingAGroupTakesItsSongsAndKeepsTheOthers() {
        let store = seeded()
        store.removeGroup(bandID)
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church"])
        XCTAssertNil(store.song(bandSong))
        XCTAssertNotNil(store.song(churchSong))
        XCTAssertNotNil(store.song(ownSong))
    }

    // MARK: Dates and lineups

    func testEachGroupKeepsItsOwnDatesAndLineupWhileAnotherIsOpen() {
        let store = seeded()
        XCTAssertEqual(store.nextDate.id, "sun-1")
        store.saveLineup(Lineup(entries: [LineupEntry(songID: churchSong)]), for: "sun-1")
        XCTAssertEqual(store.lineup(for: "sun-1").entries.map(\.songID), [churchSong])
        store.open(group: bandID)
        XCTAssertEqual(store.nextDate.id, "gig-1", "the band's first date is the open group's now")
        XCTAssertTrue(store.lineup(for: "sun-1").entries.isEmpty, "New Life's lineup is not the band's")
        XCTAssertEqual(Set(store.lineupDates().map(\.group.church.name)), ["New Life Church", "The Wanderers"], "Home lists both groups' dates")
        store.open(group: churchID)
        XCTAssertEqual(store.lineup(for: "sun-1").entries.map(\.songID), [churchSong], "and it is there again when New Life opens")
        XCTAssertEqual(store.lineupSongs(for: "sun-1").map(\.id), [churchSong])
    }

    func testLineupListsEveryGroupsDatesSoonestFirstWhicheverGroupIsOpen() {
        let store = seeded()
        let before = store.lineupDates().map(\.id)
        let gigs = store.lineupDates().filter { $0.group.id == bandID }
        XCTAssertEqual(gigs.first?.date.songs, 6, "the count of songs the server said, kept for the group that is not open")
        XCTAssertEqual(before.count, 5, "two Sundays of New Life and three dates of The Wanderers")
        store.open(group: bandID)
        XCTAssertEqual(store.lineupDates().map(\.id), before)
        XCTAssertEqual(store.lineupDates().filter { $0.group.id == bandID }.map(\.date.id), ["gig-1", "reh-1", "gig-2"])
    }

    func testTheServersDatesForAnotherGroupReplaceTheOnesKept() {
        let store = seeded()
        let (first, second) = ("6A6A6A6A-4019-42AF-B2B2-5CA463ED2D91", "6A6A6A6A-4019-42AF-B2B2-5CA463ED2D92")
        let me = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
        let gig = { (id: String, days: Double) in
            readDate(
                serverDate(
                    id, team: "7E0481C8-C4FA-45E4-A5F3-32083E14130E", at: PLClock.now.addingTimeInterval(86_400 * days), parts: [(me, "Drums")],
                    songs: [self.bandSong], kind: "gig"))
        }
        func band() -> [LineupDate] { store.lineupDates().filter { $0.group.id == bandID } }
        store.applyParkedDates([gig(first, 3), gig(second, 9)], to: bandID)
        // The seed's three gigs were made on this phone, so the server's list says nothing of them.
        XCTAssertEqual(band().map(\.date.id).filter { $0.count == 36 }, [first, second])
        XCTAssertEqual(band().first { $0.date.id == first }?.date.myParts, ["Drums"])
        store.inGroup(bandID) { band in
            band.mutate { $0.readyEvent(.marked(date: first, song: self.bandSong)) }
            band.enqueue(.ready(first, self.bandSong))
        }
        store.applyParkedDates([gig(first, 3)], to: bandID)
        XCTAssertEqual(band().map(\.date.id).filter { $0.count == 36 }, [first], "a date the server no longer lists is gone")
        XCTAssertEqual(band().first { $0.date.id == first }?.progress?.ready, 1)
    }

    func testReadyMarksBelongToTheGroupTheyWereMadeIn() {
        let store = seeded()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: churchSong)]), for: "sun-1")
        store.setReady(true, for: churchSong)
        XCTAssertTrue(store.isReady(churchSong))
        store.open(group: bandID)
        XCTAssertFalse(store.isReady(churchSong), "the band's This Sunday has no such mark")
        store.open(group: churchID)
        XCTAssertTrue(store.isReady(churchSong))
        XCTAssertTrue(relaunched().isReady(churchSong), "and the mark survives a relaunch")
    }

    // MARK: Groups and members

    func testMembersAndNameOfAGroupThatIsNotOpenAreKeptForIt() {
        let store = seeded()
        let lotte = UUID()
        let members = [MemberDTO(userID: lotte, displayName: "Lotte Smit", role: .member, teamIDs: [], part: "Vocals")]
        store.applyMembers(members, to: bandID)
        XCTAssertEqual(store.groups.first { $0.id == bandID }?.members, 1)
        store.renameGroup(bandID, to: "The Roamers")
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church", "The Roamers"])
        store.open(group: bandID)
        XCTAssertEqual(store.churchName, "The Roamers")
        XCTAssertEqual(store.people.map(\.name), ["Lotte Smit"])
        XCTAssertEqual(store.teamName, "The Roamers", "a band's one team carries the band's name, so it is renamed with it")
    }

    func testOpeningAGroupMovesTheOpenMarkAndTheTabs() {
        let store = seeded()
        XCTAssertEqual(store.groups.map(\.isOpen), [true, false])
        XCTAssertEqual(store.churchName, "New Life Church")
        XCTAssertEqual(store.kind, .church)
        store.open(group: bandID)
        XCTAssertEqual(store.groups.map(\.isOpen), [false, true])
        XCTAssertEqual(store.churchName, "The Wanderers")
        XCTAssertEqual(store.kind, .band)
        XCTAssertEqual(store.account?.teamID, UUID(uuidString: "7E0481C8-C4FA-45E4-A5F3-32083E14130E"), "the band's team comes with it")
        XCTAssertTrue(store.hasSeveralGroups)
    }

    func testGroupFeedsAreKeptApart() {
        let store = seeded()
        store.open(group: bandID)
        _ = store.post(.post, body: "Bring a capo")
        XCTAssertEqual(store.feed().map(\.body), ["Bring a capo"])
        store.open(group: churchID)
        XCTAssertFalse(store.feed().map(\.body).contains("Bring a capo"))
        store.open(group: bandID)
        XCTAssertEqual(store.feed().map(\.body), ["Bring a capo"])
    }

    // MARK: Ink and notes

    func testMyNotesFollowTheSongAndTheTeamsSharedNotesStayWithTheirGroup() {
        let store = seeded()
        store.setLineNote("Hold the last chord", for: churchSong, section: 0, line: 0)
        store.setSharedLineNotes([LineNote(section: 0, line: 0, text: "Anna: softer here", author: "Anna")], for: churchSong)
        XCTAssertEqual(store.shownLineNotes(churchSong).map(\.text), ["Hold the last chord", "Anna: softer here"])
        store.open(group: bandID)
        XCTAssertEqual(store.lineNotes(churchSong).map(\.text), ["Hold the last chord"], "this person's own note stays on the song")
        XCTAssertTrue(store.sharedLineNotes(churchSong).isEmpty, "the other group's shared note is not shown in the band")
        store.open(group: churchID)
        XCTAssertEqual(store.sharedLineNotes(churchSong).map(\.text), ["Anna: softer here"])
        XCTAssertEqual(relaunched().shownLineNotes(churchSong).map(\.text), ["Hold the last chord", "Anna: softer here"])
    }

    func testSharedDrawingsStayWithTheirGroup() {
        let store = seeded()
        let anchor = InkAnchor(section: 0, line: 0, segment: 0)
        let layer = InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [InkGroup(anchor: anchor, drawing: Data([1, 2, 3]))])
        store.setSharedInk([layer], for: churchSong)
        XCTAssertEqual(store.sharedInk(churchSong, key: "D", capo: 0, lyricsOnly: false), [layer])
        store.open(group: bandID)
        XCTAssertTrue(store.sharedInk(churchSong, key: "D", capo: 0, lyricsOnly: false).isEmpty)
        store.open(group: churchID)
        XCTAssertEqual(store.sharedInk(churchSong, key: "D", capo: 0, lyricsOnly: false), [layer])
    }

    // MARK: Practice

    func testPracticeTargetsTheNextDateOfAnyGroupAndKeepsItsReadyMarksWhenAnotherGroupOpens() throws {
        let store = seeded()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: churchSong)]), for: "sun-1")
        var target = try XCTUnwrap(store.practiceTarget())
        guard case .date(let group, let id, _) = target.source else { return XCTFail("a date to practise for, got \(target.source)") }
        XCTAssertEqual(group, churchID)
        XCTAssertEqual(id, "sun-1")
        XCTAssertEqual(target.songs.map(\.id), [churchSong])
        store.setReady(true, for: churchSong)
        store.open(group: bandID)
        target = try XCTUnwrap(store.practiceTarget())
        XCTAssertEqual(target.total, 1, "New Life's setlist is still the next date with songs")
        XCTAssertTrue(target.songs.isEmpty, "and its ready mark, kept for it, leaves nothing to practise")
    }

    // MARK: Prefs

    func testMySettingsOnASongFollowThePersonAcrossGroups() {
        let store = seeded()
        store.update(ownSong) { $0.capo = 3 }
        store.update(churchSong) { $0.practiceBpm = 60 }
        store.open(group: bandID)
        XCTAssertEqual(store.prefs(ownSong).capo, 3)
        XCTAssertEqual(store.prefs(churchSong).practiceBpm, 60)
        XCTAssertEqual(relaunched().prefs(churchSong).practiceBpm, 60)
    }

    func testASettingOnAnotherGroupsSongWaitsInThatGroupsQueue() {
        let store = seeded()
        store.update(bandSong) { $0.capo = 2 }
        XCTAssertEqual(store.inGroup(bandID) { $0.outbox.waiting }, [.prefs(bandSong)])
        XCTAssertTrue(store.outbox.waiting.isEmpty, "the open group's queue is not touched")
        XCTAssertEqual(store.groupsWithWaitingChanges, [bandID])
    }

    func testAnOwnSongsTeamTempoIsNotChangedByPracticeTempo() {
        let store = seeded()
        store.update(ownSong) { $0.practiceBpm = 50 }
        XCTAssertEqual(store.song(ownSong)?.bpm, 72)
    }

    // MARK: Sync bookkeeping

    func testEachGroupKeepsItsOwnQueueAndTheCountsAddThemUp() {
        let store = seeded()
        store.enqueue(.song(churchSong))
        XCTAssertEqual(store.outbox.waiting, [.song(churchSong)])
        XCTAssertEqual(store.waitingChangeCount, 1)
        store.open(group: bandID)
        XCTAssertTrue(store.outbox.waiting.isEmpty, "the band's queue is its own")
        XCTAssertEqual(store.waitingChangeCount, 1, "while New Life's change is still counted")
        XCTAssertEqual(store.groupsWithWaitingChanges, [churchID])
        store.open(group: churchID)
        XCTAssertEqual(store.outbox.waiting, [.song(churchSong)])
        XCTAssertEqual(relaunched().outbox.waiting, [.song(churchSong)], "a waiting change survives a relaunch")
    }

    func testAChangeOnItsWayStaysOnItsWayWhenAnotherGroupOpensMeanwhile() {
        let store = seeded()
        store.enqueue(.song(churchSong))
        XCTAssertEqual(store.beginSending(), .song(churchSong))
        XCTAssertEqual(store.outbox.sending, .song(churchSong))
        store.open(group: bandID)
        store.open(group: churchID)
        XCTAssertEqual(store.outbox.sending, .song(churchSong), "the round that is sending it owns the group and finishes or refuses it there")
        XCTAssertTrue(store.outbox.waiting.isEmpty)
    }

    func testEveryGroupHasItsOwnSyncRowAndSyncStampAndBlockedStateRead() {
        let store = seeded()
        store.enqueue(.song(churchSong))
        XCTAssertEqual(store.outbox.waiting, [.song(churchSong)])
        XCTAssertEqual(store.inGroup(bandID) { $0.outbox.waiting }, [], "each group reads its own sync row")
        XCTAssertFalse(store.openGroupBlocked)
        XCTAssertTrue(store.isSynced)
    }

    // MARK: The saved file

    func testTheFileHoldsTheOpenGroupBesideThePersonAndTheOtherGroupUnderParked() throws {
        let store = seeded()
        store.saveLineup(Lineup(entries: [LineupEntry(songID: churchSong)]), for: "sun-1")
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("church.json"))) as? [String: Any])
        let account = try XCTUnwrap(saved["account"] as? [String: Any])
        XCTAssertEqual((account["church"] as? [String: Any])?["id"] as? String, churchID.uuidString)
        XCTAssertEqual((saved["lineups"] as? [String: Any])?.keys.sorted(), ["sun-1"])
        XCTAssertEqual((saved["services"] as? [[String: Any]])?.map { $0["id"] as? String }, ["sun-1", "sun-2"])
        XCTAssertEqual((saved["customSongs"] as? [[String: Any]])?.compactMap { $0["id"] as? String }.sorted(), [churchSong, ownSong])
        let parked = try XCTUnwrap(saved["parked"] as? [String: Any])
        XCTAssertEqual(parked.keys.sorted(), [bandID.uuidString])
    }

    private func storeFromFixture() throws -> (Store, URL) {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Store/church-two-groups.church")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture, to: dir.appendingPathComponent("church.json"))
        return (Store(directory: dir), fixture)
    }

    /// The fixture is `church.json` as the release before the groups were held one way saved it from `seedTwoGroups`, after a lineup, a ready
    /// mark, a note, a shared note, a shared drawing, two settings and a waiting change.
    func testAFileSavedWithTwoGroupsReadsWithEveryValue() throws {
        let (store, _) = try storeFromFixture()
        XCTAssertEqual(store.groups.map(\.church.name), ["New Life Church", "The Wanderers"])
        XCTAssertEqual(store.churchName, "New Life Church")
        XCTAssertEqual(store.nextDate.id, "sun-1")
        XCTAssertEqual(store.lineup(for: "sun-1").entries.map(\.songID), [churchSong])
        XCTAssertTrue(store.isReady(churchSong))
        XCTAssertEqual(store.shownLineNotes(churchSong).map(\.text), ["Hold the last chord", "Anna: softer here"])
        XCTAssertEqual(store.sharedInk(churchSong, key: "D", capo: 0, lyricsOnly: false).count, 1)
        XCTAssertEqual(store.prefs(ownSong).capo, 3)
        XCTAssertTrue(store.outbox.waiting.contains(.song(churchSong)))
        let bandDates = store.lineupDates(now: Date(timeIntervalSince1970: 0)).filter { $0.group.id == bandID }
        XCTAssertEqual(Set(bandDates.map(\.date.id)), ["gig-1", "reh-1", "gig-2"])
        XCTAssertEqual(store.inGroup(bandID) { $0.outbox.waiting }, [.prefs(bandSong)])
        XCTAssertEqual(store.song(bandSong)?.title, "House of the Rising Sun")
        XCTAssertEqual(store.song(ownSong)?.own, true)
        store.open(group: bandID)
        XCTAssertEqual(store.nextDate.id, "gig-1")
        XCTAssertEqual(store.people.count, 4)
        XCTAssertEqual(store.outbox.waiting, [.prefs(bandSong)])
        store.open(group: churchID)
        XCTAssertEqual(store.lineup(for: "sun-1").entries.map(\.songID), [churchSong])
    }

    func testAFileSavedWithTwoGroupsSavesBackWithTheSameValues() throws {
        let (store, fixture) = try storeFromFixture()
        store.save()
        let read = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fixture), options: .mutableContainers) as? NSMutableDictionary)
        // The fields changed since that release: each group's sync row gains the new ones, each at its default, `dateList` took the place of the
        // flag `pastDatesRead`, each date gains who the server named without the app, the file says its settings were counted, the person gains
        // the looks of their libraries (issue #1270), and the file names who the phone holds (`HeldMarks`). The settings that wait to be sent say
        // which: every one but the progress mark (issue #1649), and the note that waits to be sent says that it does.
        // The seed's dates are in no list of the server's, so those with nothing waiting read as refused by that release, each under a new key;
        // `sun-1` waits to be sent. The file and each group's sync row gain the record of unsent changes, in which the person's own song waits
        // to go whole, since that release kept nothing of what the server holds of it.
        let written = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("church.json"))) as? NSDictionary)
        for (row, refused) in [("sync", ["sun-2"]), ("parked.\(bandID.uuidString).rows.sync", ["gig-1", "gig-2", "reh-1"])] {
            let sync = try XCTUnwrap(read.value(forKeyPath: row) as? NSMutableDictionary, row)
            sync["unheardSongSaves"] = [String: Any]()
            sync["unsentDateWords"] = [String: Any]()
            sync["fewestSets"] = [String: Any]()
            sync["unsentEventWords"] = [String: Any]()
            sync["removedSongsRead"] = false
            sync["plannedValuesRead"] = false
            sync["dateList"] = "due"
            sync["pastDatesRead"] = nil
            let firstSaves = try XCTUnwrap(written.value(forKeyPath: "\(row).firstSaves") as? NSDictionary, row)
            XCTAssertEqual(firstSaves.allKeys.compactMap { $0 as? String }.sorted(), refused)
            sync["firstSaves"] = firstSaves
            sync["keyNameShifts"] = [String: Any]()
            sync["keysSentUnread"] = [Any]()
            sync["unsent"] = ["ownSongs": [String: Any]()]
        }
        read["unsent"] = ["ownSongs": [ownSong: NSNull()]]
        for row in ["services", "parked.\(bandID.uuidString).rows.services"] {
            let dates = try XCTUnwrap(read.value(forKeyPath: row) as? [NSMutableDictionary], row)
            for date in dates { date["people"] = [String: Any]() }
        }
        let waiting = try XCTUnwrap(read.value(forKeyPath: "prefs.\(bandSong)") as? NSMutableDictionary)
        waiting["unsent"] = [
            "key": 1, "capo": 1, "lyricsOnly": 1, "textSize": 1, "columns": 1, "showNotes": 1, "showDiagrams": 1, "practiceBpm": 1, "marks": 1,
            "addedChords": 1,
        ]
        let notes = try XCTUnwrap(read.value(forKeyPath: "lineNotes.\(churchSong)") as? [NSMutableDictionary])
        for note in notes { note["unsent"] = true }
        read["heldSettingsCounted"] = true
        read["marks"] = ["group-\(bandID.uuidString)", "group-\(churchID.uuidString)", "person-3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"]
        read["libraryLooks"] = ["entries": [String: Any](), "clock": 0] as [String: Any]
        XCTAssertEqual(Set(written.allKeys.compactMap { $0 as? String }), Set(read.allKeys.compactMap { $0 as? String }))
        for key in read.allKeys.compactMap({ $0 as? String }) {
            XCTAssertEqual(written[key] as? NSObject, read[key] as? NSObject, "\(key) reads and saves the same")
        }
    }
}
