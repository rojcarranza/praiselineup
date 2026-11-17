import XCTest
@testable import PraiseLineup

/// Intent (PLS-277, the captain's plan): "A song's Versions list reads the server's revision history (GET songs/{id}/revisions), so a leader
/// can restore any saved version from any device, not only the last ten kept on this device." The answer is in the shape of the backend's `RevisionDTO`.
@MainActor
final class ServerVersionsTests: SyncTestCase {
    private var revisionsPath: String { "GET churches/\(church)/songs/\(song)/revisions" }
    private var revisionsJSON: String {
        #"[{"version":3,"chordpro":"{title: Holy}\n[G]Holy holy","authorID":"\#(me)","savedAt":"2026-10-30T12:00:00Z"},{"version":1,"chordpro":"{title: Holy}\n[D]Holy","savedAt":"2026-10-30T10:55:55Z"}]"#
    }

    func testTheVersionsListIsTheServersNewestFirstEachWithItsOwnChart() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes[revisionsPath] = { _ in (200, self.revisionsJSON) }
        let fetched = await engine.serverRevisions(of: song)
        let list = try XCTUnwrap(fetched)
        XCTAssertEqual(list.map(\.number), [3, 1], "newest first, numbered as the server numbers them")
        XCTAssertEqual(list[0].song.chordPro, "{title: Holy}\n[G]Holy holy")
        XCTAssertEqual(list[1].song.chordPro, "{title: Holy}\n[D]Holy")
        XCTAssertEqual(list[0].song.id, song)
        XCTAssertEqual(list[0].song.title, store.song(song)?.title, "the rest of the song stays as it is now")
    }

    func testAnUnreachableServerLeavesTheVersionsOnThisDevice() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.offline = true
        let list = await engine.serverRevisions(of: song)
        XCTAssertNil(list)
    }

    func testASongNotOnTheServerAsksNothing() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        let calls = await requests { _ = await engine.serverRevisions(of: "typed-song") }
        XCTAssertEqual(calls.filter { $0.hasSuffix("revisions") }, [])
    }
}
