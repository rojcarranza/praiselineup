import XCTest

@testable import Domain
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
        let list = try await listed(engine, song)
        XCTAssertEqual(list.map(\.number), [3, 1], "newest first, numbered as the server numbers them")
        XCTAssertEqual(list[0].song.chordPro, "{title: Holy}\n{copyright: Public domain}\n[G]Holy holy")
        XCTAssertEqual(list[1].song.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy")
        XCTAssertEqual(list[0].song.id, song)
        XCTAssertEqual(list[0].song.title, store.song(song)?.title, "the rest of the song stays as it is now")
    }

    func testAnUnreachableServerIsToldApartFromNoVersions() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.offline = true
        let answer = await engine.serverRevisions(of: song)
        XCTAssertEqual(answer, .unreachable, "not reached is not the same as no versions")
        XCTAssertEqual(VersionsLoad.loading.after(.answered(answer, device: [])), .unreachable([]))
    }

    /// Intent (the captain's decision on the gate's review): only a server that was not reached is unreachable. A server that answered
    /// and refused, such as a 404 for a song a leader deleted, lists this device's versions quietly, since Try again could never help.
    func testAServerThatAnsweredWithARefusalIsNotUnreachable() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes[revisionsPath] = { _ in (404, #"{"message":"Not found"}"#) }
        let answer = await engine.serverRevisions(of: song)
        XCTAssertEqual(answer, .notOnServer, "the server answered, so it was reached")
    }

    func testASongNotOnTheServerAsksNothing() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        var answer = ServerVersions.unreachable
        let calls = await requests { answer = await engine.serverRevisions(of: "typed-song") }
        XCTAssertEqual(calls.filter { $0.hasSuffix("revisions") }, [])
        XCTAssertEqual(answer, .notOnServer)
        let device = SongRevision(date: nil, song: Song(id: "typed-song", title: "T", artist: "A", key: "D", time: "4/4", bpm: 70, chordPro: "x"), number: nil)
        XCTAssertEqual(
            VersionsLoad.loading.after(.answered(answer, device: [device])), .shown([device]), "a song not on the server lists this phone's versions")
    }

    func testAVersionTheServerGaveNoDateKeepsItsNumberAndShowsNoDate() async throws {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.routes[revisionsPath] = { _ in (200, #"[{"version":2,"chordpro":"{title: Holy}\n[G]Holy"},{"version":1,"chordpro":"{title: Holy}\n[D]Holy"}]"#)
        }
        let list = try await listed(engine, song)
        XCTAssertEqual(list.map(\.number), [2, 1])
        XCTAssertEqual(list.map(\.date), [nil, nil], "no invented 1970 date")
        XCTAssertEqual(Set(list.map(\.id)).count, 2, "each row stays its own")
    }

    /// Intent (the gate's review of PLS-277): the conflict alert says "Both are kept in the song's history". When the person keeps theirs,
    /// mine never reaches the server, so the Versions sheet lists it beside the server's versions, still restorable; theirs, which the server holds, is listed once.
    func testMyEditLostInAConflictStaysBesideTheServersVersions() async throws {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n[D]Holy mine"
        store.saveEdited(mine)
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(theirs)]}"#)
        }
        await engine.syncNow()
        let conflict = try XCTUnwrap(store.conflicts.first)
        store.resolve(conflict, choosing: .theirs)

        let theirsChart = try XCTUnwrap((try JSONSerialization.jsonObject(with: Data(theirs.utf8)) as? [String: Any])?["chordpro"] as? String)
        let server = [
            ["version": 2, "chordpro": theirsChart, "savedAt": "2099-01-01T00:00:00Z"],
            ["version": 1, "chordpro": "{title: Holy}\n[D]Holy", "savedAt": "2000-01-01T00:00:00Z"],
        ]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: server), as: UTF8.self)
        SyncStub.routes[revisionsPath] = { _ in (200, json) }
        let fromServer = try await listed(engine, song)

        let shown = SongRevision.merged(server: fromServer, device: store.revisions(of: song))
        XCTAssertEqual(shown.map(\.number), [2, nil, 1], "the server's newest, my kept edit from the clash, the server's first")
        XCTAssertEqual(shown[1].song.chordPro, "{title: Holy}\n{copyright: Public domain}\n[D]Holy mine")
        XCTAssertEqual(shown.filter { $0.song.chordPro == "{title: Holy}\n{copyright: Public domain}\n[D]Holy theirs" }.count, 1, "theirs is listed once")
    }

    /// Intent (the captain's decision on the gate's review): offline, the Versions sheet says the server could not be reached and offers
    /// Try again, and still lists the versions this device kept for a sync conflict, which the server never held, so they stay restorable.
    /// The versions this device numbered are the server's, so they wait for the server.
    func testOfflineTheVersionsKeptFromAConflictStayRestorableAndTryAgainLoadsAgain() async {
        let (_, _, engine) = await signedIn()
        await engine.syncNow()
        SyncStub.offline = true
        let answer = await engine.serverRevisions(of: song)
        func version(_ chart: String, _ number: Int?) -> SongRevision {
            SongRevision(date: nil, song: Song(id: song, title: "Holy", artist: "A", key: "D", time: "4/4", bpm: 70, chordPro: chart), number: number)
        }
        let kept = version("{title: Holy}\n[D]Holy mine", nil)
        let numbered = version("{title: Holy}\n[D]Holy", 1)
        let offline = VersionsLoad.loading.after(.answered(answer, device: [numbered, kept]))
        XCTAssertEqual(offline, .unreachable([kept]), "only the version kept from the conflict, not the one the server numbered")
        XCTAssertEqual(offline.after(.retry), .loading, "Try again asks the server again")
        XCTAssertEqual(VersionsLoad.shown([]).after(.retry), .shown([]), "a shown list is not asked again")
        XCTAssertEqual(
            VersionsLoad.shown([]).after(.answered(.unreachable, device: [kept])), .shown([]), "a late answer never changes the rows under the finger")
    }

    private func listed(_ engine: SyncEngine, _ id: String) async throws -> [SongRevision] {
        let answer = await engine.serverRevisions(of: id)
        guard case .list(let list) = answer else {
            XCTFail("the server's list was not returned: \(answer)")
            throw CancellationError()
        }
        return list
    }
}
