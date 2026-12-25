import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-492 change 22, "Ready marks are kept for each date's song ... old marks show on new setlists"): a ready mark belongs to
/// the date it was made for, so a mark on this Sunday's song does not show on the same song for another date, and the marks of a date
/// that has ended go with it. Fixtures: a pull of the server's own marks (the canned answers of `SyncTestCase`) and a store saved
/// before marks were kept per date.
@MainActor
final class ReadyMarksTests: SyncTestCase {
    private var sunday2: String { "24F4D73A-BD66-42E5-A0E4-0F10380D4F0E" }
    private var lineupSong2: String { "A13C3D93-A2A2-43B3-A868-71696569F56C" }

    /// The same song on a second, later date, and the person's mark on the first date only.
    private func twoDatesChanges() -> String {
        let second = sundayJSON()
            .replacingOccurrences(of: sunday, with: sunday2)
            .replacingOccurrences(of: lineupSong, with: lineupSong2)
            .replacingOccurrences(of: "2036-11-08", with: "2036-11-15")
        let mark = #"{"lineupSongID":"\#(lineupSong)","userID":"\#(me)","ready":true,"updatedAt":"2026-10-30T10:55:56Z"}"#
        return
            #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sundayJSON()),\#(second)],"readyMarks":[\#(mark)],"songs":[\#(songJSON)]}"#
    }

    func testAMarkOnOneDateIsNotAMarkOnTheSameSongForAnotherDate() async {
        let (store, _, engine) = await signedIn(role: "member", changes: twoDatesChanges())
        await engine.syncNow()
        XCTAssertTrue(store.isReady(song, on: sunday))
        XCTAssertFalse(store.isReady(song, on: sunday2), "the later date's setlist starts with nothing marked")
        XCTAssertEqual(store.state.readyMarks.count(of: [song], on: sunday2), 0)
    }

    func testAMarkOnASongOfAnEndedDateIsClearedByThePull() async {
        let (store, _, engine) = await signedIn(role: "member", changes: twoDatesChanges())
        store.mutate { $0.readyEvent(.marked(date: "last-week", song: self.song)) }
        await engine.syncNow()
        XCTAssertFalse(store.state.readyMarks.isReady(song, on: "last-week"))
        XCTAssertNil(store.state.readyMarks.byDate["last-week"])
    }

    func testAMarkTakenOffOnTheServerForALaterDateIsTakenOffHere() async {
        let (store, _, engine) = await signedIn(role: "member", changes: twoDatesChanges())
        await engine.syncNow()
        store.mutate { $0.readyEvent(.marked(date: self.sunday2, song: self.song)) }
        XCTAssertTrue(store.isReady(song, on: sunday2))
        await engine.syncNow()
        XCTAssertFalse(store.isReady(song, on: sunday2), "the server holds no mark for the later date's lineup song, so a pull takes it off")
        XCTAssertTrue(store.isReady(song, on: sunday), "and This Sunday's mark, which the server holds, stays")
    }

    func testAStoreSavedBeforeMarksWereKeptPerDateKeepsThisSundaysMarksOnly() throws {
        let saved = FileManager.default.temporaryDirectory.appendingPathComponent("pl-ready-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: saved, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: saved) }
        let first = SampleGroup.lineup[0]
        let json = #"{"customSongs":[],"prefs":{},"ready":["\#(first)","not-on-this-sunday"],"teamBpm":{}}"#
        try json.write(to: saved.appendingPathComponent("church.json"), atomically: true, encoding: .utf8)
        let store = Store(directory: saved)
        XCTAssertTrue(store.isReady(first), "a mark on a song of This Sunday stays")
        XCTAssertFalse(store.isReady("not-on-this-sunday"), "an old mark on a song that is not on This Sunday goes")
        XCTAssertNil(store.state.ready, "the old set is read once")
        XCTAssertTrue(Store(directory: saved).isReady(first), "and the migrated marks are kept")
    }

    func testMarksMoveWithARenamedDateAndSongAndEndWithARemovedDateOrSong() {
        var marks = ReadyMarks().after(.marked(date: "a", song: "s")).after(.marked(date: "b", song: "s"))
        marks = marks.after(.dateRenamed(from: "a", to: "a2")).after(.songRenamed(from: "s", to: "s2"))
        XCTAssertTrue(marks.isReady("s2", on: "a2"))
        XCTAssertTrue(marks.isReady("s2", on: "b"))
        marks = marks.after(.dateRemoved("b"))
        XCTAssertFalse(marks.hasAny(on: "b"))
        XCTAssertTrue(marks.after(.songForgotten("s2")).isEmpty)
    }
}

@MainActor
final class ReadyMarksParkedMigrationTests: XCTestCase {
    /// Intent (review of PLS-492 change 22): a store saved with a parked group's old ready set keeps the marks on that group's next date.
    func testAParkedGroupsOldSetBecomesItsNextDatesMarks() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-ready-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let group = UUID().uuidString
        let store = Store(directory: dir)
        let soon = GroupDate(id: "d-soon", date: .now.addingTimeInterval(86_400 * 3))
        let later = GroupDate(id: "d-later", date: .now.addingTimeInterval(86_400 * 10))
        let church = GroupDTO(id: UUID(uuidString: group)!, name: "G", country: "NL", ccliLicenceNumber: nil, role: .member)
        store.mutate {
            var parked = ParkedGroup(church: church)
            parked.services = [later, soon]
            parked.lineups = [
                "d-soon": Lineup(entries: [LineupEntry(songID: "a")]), "d-later": Lineup(entries: [LineupEntry(songID: "a"), LineupEntry(songID: "b")]),
            ]
            parked.ready = ["a", "gone"]
            $0.parked = [group: parked]
            $0.migrateLegacyReady()
        }
        let marks = try XCTUnwrap(store.state.parked[group]?.readyMarks)
        XCTAssertTrue(marks.isReady("a", on: "d-soon"))
        XCTAssertFalse(marks.isReady("a", on: "d-later"))
        XCTAssertFalse(marks.isReady("gone", on: "d-soon"))
        XCTAssertNil(store.state.parked[group]?.ready)
    }
}
