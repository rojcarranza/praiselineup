// `DateHistoryTests` (what the group's whole date list brings for the Earlier list: a missing past date
// arrives with its setlist and the chart of a song removed since, a queued change and a queued removal win, and a passed date a leader removes
// leaves Earlier, sends one delete and stays gone)

import XCTest

@testable import PraiseLineup

/// The group's whole date list and Home's Earlier list. Intent: a phone that dropped its past dates before they were kept gets each back with
/// its setlist; a change still waiting to be sent wins, a removal too. When the list is read is `DateListTests`'.
@MainActor
final class DateHistoryTests: SyncTestCase {
    private let empty = #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#

    private func pastJSON(id: String, daysAgo: Int = 9, deleted: Bool = false) -> String {
        let at = ISO8601DateFormatter().string(from: Date.now.addingTimeInterval(-86_400 * Double(daysAgo)))
        let json = sundayJSON().replacingOccurrences(of: #""id":"\#(sunday)""#, with: #""id":"\#(id)""#).replacingOccurrences(
            of: "2036-11-08T09:00:00Z", with: at)
        return deleted ? json.replacingOccurrences(of: #""id":"\#(id)","#, with: #""id":"\#(id)","deletedAt":"2026-10-30T11:00:00Z","#) : json
    }

    func testAMissingPastDateArrivesWithItsSetlist() async {
        let (store, _, engine) = await signedIn(changes: empty.replacingOccurrences(of: #"[]}"#, with: "[\(songJSON)]}"))
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, "[\(self.pastJSON(id: self.other))]") }
        await engine.syncNow()
        guard case .ended(let past) = store.lookup(other) else { return XCTFail("the past date is kept") }
        XCTAssertEqual(store.lineup(for: past.id).entries.map(\.songID), [song], "with its setlist")
        XCTAssertTrue(store.isPassedDate(other), "stage mode on it is practice")
        XCTAssertFalse(store.isPassedDate(nil))
        XCTAssertEqual(store.earlierDates().map(\.date.id), [other])
    }

    /// Intent (docs/TECH-SPEC.md, "Delete or archive a song"; issue #1404): a setlist keeps playing a song a leader removed, also on a date that
    /// only the group's date list brings.
    func testAMissingPastDateArrivesWithTheChartOfASongRemovedSince() async {
        let archived = songJSON.replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        let (store, _, engine) = await signedIn(changes: empty.replacingOccurrences(of: #"[]}"#, with: "[\(archived)]}"))
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, "[\(self.pastJSON(id: self.other))]") }
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: other).entries.map(\.songID), [song])
        XCTAssertEqual(store.song(song)?.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy")
    }

    func testAChangeWaitingToBeSentWinsOverTheServersCopy() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        SyncStub.offline = true
        store.mutate { $0.sync?.move(.enqueue(.sunday(self.other))) }
        XCTAssertNil(store.state.services?.first { $0.id == other }, "the date is queued but not held")
        store.applyDateList([readDate(pastJSON(id: other))])
        XCTAssertNil(store.state.services?.first { $0.id == other }, "the server's copy is not taken over a queued change")
    }

    func testARemovedDateStaysRemoved() async {
        let (store, _, engine) = await signedIn(changes: empty)
        await engine.syncNow()
        store.applyDateList([readDate(pastJSON(id: other))])
        SyncStub.offline = true
        store.removeService(other)
        let removed = readDate(pastJSON(id: other))
        let deleted = readDate(pastJSON(id: "AAAAAAAA-6C53-4F1B-8A5B-3D6D6B0C5E11", deleted: true))
        store.applyDateList([removed, deleted])
        XCTAssertEqual(store.lookup(other), .gone)
        XCTAssertNil(store.state.services?.first { $0.id == "AAAAAAAA-6C53-4F1B-8A5B-3D6D6B0C5E11" })
    }

    /// Intent (the captain's ask to clean up a mistaken passed date): a leader removes a passed date, it leaves Earlier at once, one delete goes
    /// to the server, and the next pull does not bring it back.
    func testRemovingAPastDateLeavesEarlierAndSendsOneDelete() async {
        let (store, _, engine) = await signedIn(changes: empty)
        SyncStub.routes["GET churches/\(church)/sundays"] = { _ in (200, "[\(self.pastJSON(id: self.other))]") }
        await engine.syncNow()
        guard case .ended = store.lookup(other) else { return XCTFail("the past date is held") }
        SyncStub.routes["DELETE churches/\(church)/sundays/\(other)"] = { _ in
            SyncStub.routes["GET churches/\(self.church)/sundays"] = { _ in (200, "[]") }
            return (204, "")
        }
        store.removeService(other)
        XCTAssertEqual(store.lookup(other), .gone)
        XCTAssertTrue(store.earlierDates().isEmpty, "it leaves Earlier at once")
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE churches/\(church)/sundays/\(other)" }.count, 1)
        XCTAssertEqual(store.lookup(other), .gone, "and stays gone")
    }
}
