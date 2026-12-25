import XCTest

@testable import Domain
@testable import PraiseLineup

/// A change to a date made on this phone while `/changes` is on its way (issue #1350): the phone leaves that date out of the
/// answer, so it has to ask for it again.
@MainActor
final class ReadyDuringPullTests: SyncTestCase {
    /// The server's one published date as last saved. `/changes` sends it only when it changed after the `since` the phone sent,
    /// as the backend does.
    private final class DateServer {
        var date = ""
        private let start = Date(timeIntervalSince1970: 1_793_357_754)
        private var now = 0
        private var changedAt = 0

        func save(_ date: String) {
            now += 1
            changedAt = now
            self.date = date
        }

        func changes(since query: String?, songs: String) -> String {
            let since = query.flatMap { ISO8601DateFormatter().date(from: $0.replacingOccurrences(of: "since=", with: "")) }
            let sent = since.map { $0 >= start + Double(changedAt) } == true ? "" : date
            now += 1
            let time = (start + Double(now)).formatted(.iso8601)
            return #"{"notes":[],"serverTime":"\#(time)","prefs":[],"sundays":[\#(sent)],"readyMarks":[],"songs":[\#(songs)]}"#
        }
    }

    /// SetlistSync, PhonesAgree: once a phone has sent everything and asked, it shows what the server holds.
    func testALeadersChangeThatArrivesDuringAReadyTapIsStillShown() async {
        let server = DateServer()
        server.save(sundayJSON())
        stubChurch(role: "member")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, server.changes(since: SyncStub.log.last?.query, songs: self.songJSON)) }
        let (store, _, engine) = await device(at: dir)
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.bpm, 80)

        // A leader changes the tempo; the member taps Ready while the ask that brings it is on its way.
        server.save(sundayJSON().replacingOccurrences(of: #""tempo":80"#, with: #""tempo":100"#))
        nonisolated(unsafe) var tapped = false
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            if !tapped { store.setReady(true, for: self.song) }
            tapped = true
            return (200, server.changes(since: SyncStub.log.last?.query, songs: self.songJSON))
        }
        let ready = "PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"
        SyncStub.routes[ready] = { _ in (204, "") }
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertTrue(SyncStub.log.contains { $0.key == ready } && store.outbox.isEmpty, "the Ready mark was sent")
        XCTAssertEqual(store.lineup(for: sunday).entries.first?.bpm, 100, "the leader's tempo shows on the member's phone")
    }
}
