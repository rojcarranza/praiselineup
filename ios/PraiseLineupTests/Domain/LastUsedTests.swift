// `LastUsedTests` (the last-used mark: a song's latest earlier use wins, only the 2 dates just before are amber and
// they count dates, not weeks, a rehearsal, a removed date, the planned date and a later date are ignored while a
// coming date before the planned one counts, and a group that is not synced reads the sample schedule it plans from)

import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (captain's ask, PLS-469 piece 2): while planning, each song shows when it was last in an earlier setlist of the group, amber
/// when that was one of the 2 dates just before the planned one, so a leader sees whether a song was used the last Sundays.
@MainActor
final class LastUsedTests: XCTestCase {
    private var dir: URL!
    override func setUp() { dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-lastused-\(UUID().uuidString)", isDirectory: true) }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private let base = Date(timeIntervalSince1970: 1_793_000_000)
    private func day(_ n: Int) -> Date { base.addingTimeInterval(Double(n) * 86_400) }

    private func store(_ dates: [(String, Int, DateKind, [String])]) -> Store {
        let store = Store(directory: dir)
        store.mutate {
            $0.services = dates.map { GroupDate(id: $0.0, date: day($0.1), kind: $0.2) }
            $0.lineups = Dictionary(uniqueKeysWithValues: dates.map { ($0.0, Lineup(entries: $0.3.map { LineupEntry(songID: $0) })) })
        }
        return store
    }

    func testTheLatestEarlierUseWinsAndOnlyTheTwoDatesBeforeAreAmber() {
        let store = store([
            ("a", -28, .service, ["old", "both"]), ("b", -21, .service, ["both"]), ("c", -14, .service, ["recent"]), ("d", -7, .service, ["both"]),
            ("now", 0, .service, []),
        ])
        let used = store.lastUsed(before: GroupDate(id: "now", date: day(0)))
        XCTAssertEqual(used["both"]?.service.id, "d", "the latest earlier use")
        XCTAssertEqual(used["both"]?.recent, true)
        XCTAssertEqual(used["recent"]?.recent, true, "the second date before counts")
        XCTAssertEqual(used["old"]?.service.id, "a")
        XCTAssertEqual(used["old"]?.recent, false, "three dates back is grey")
        XCTAssertNil(used["never"], "a song with no earlier use has no mark")
    }

    func testTheWindowCountsDatesNotWeeks() {
        let store = store([("a", -90, .service, ["x"]), ("b", -80, .service, ["y"]), ("now", 0, .service, [])])
        let used = store.lastUsed(before: GroupDate(id: "now", date: day(0)))
        XCTAssertEqual(used["x"]?.recent, true, "the two dates before, however long ago")
        XCTAssertEqual(used["y"]?.recent, true)
    }

    func testARehearsalIsIgnoredAndAComingDateBeforeThePlannedOneCounts() {
        let store = store([
            ("sun", -7, .service, ["s"]), ("rehearsal", -3, .rehearsal, ["r"]), ("gig", 3, .gig, ["g"]), ("planned", 10, .service, ["p"]),
            ("later", 17, .service, ["l"]),
        ])
        let used = store.lastUsed(before: store.state.services![3])
        XCTAssertNil(used["r"], "a rehearsal is not counted")
        XCTAssertEqual(used["g"]?.service.id, "gig", "a coming date before the planned one counts")
        XCTAssertEqual(used["s"]?.recent, true, "a rehearsal does not take a place in the window")
        XCTAssertNil(used["p"], "the planned date itself is not counted")
        XCTAssertNil(used["l"], "a later date is not counted")
    }

    func testARemovedDateIsNotCounted() {
        let store = store([("kept", -14, .service, ["k"]), ("removed", -7, .service, ["z"]), ("now", 0, .service, [])])
        store.mutate { $0.services?.removeAll { $0.id == "removed" } }
        XCTAssertNil(store.lastUsed(before: GroupDate(id: "now", date: day(0)))["z"])
    }

    func testTheMarkNamesTheEarlierDateNotThePlannedOne() {
        let store = Store(directory: dir)
        store.mutate {
            $0.services = [
                GroupDate(id: "a", date: GroupDate.sunday(year: 2026, month: 11, day: 8)),
                GroupDate(id: "now", date: GroupDate.sunday(year: 2026, month: 11, day: 15)),
            ]
            $0.lineups = ["a": Lineup(entries: [LineupEntry(songID: "x")])]
        }
        let used = store.lastUsed(before: store.state.services![1])["x"]!
        XCTAssertEqual(LastUsedText.badge(used), "Last used Sun 8 Nov", "PRD screen 8's example: the date of the earlier setlist")
        XCTAssertEqual(LastUsedText.spoken(used), "last used Sunday 8 November")
    }

    func testAGroupNotSyncedReadsTheSampleScheduleItPlansFrom() {
        let store = Store(directory: dir)
        XCTAssertFalse(store.isSynced)
        let planned = SampleGroup.schedule.first { $0.id == "n8" }!
        let used = store.lastUsed(before: planned)
        for song in SampleGroup.lineup {
            XCTAssertEqual(used[song]?.service.id, "n1", "\(song) is in the sample setlist of Sun 1 Nov")
            XCTAssertEqual(used[song]?.recent, true)
        }
    }
}
