import XCTest

@testable import Domain
@testable import PraiseLineup

/// Whose words the church and the phone hold once a new song's first save has lost its answer, and whether the leader is asked. Each test
/// plays an order of `docs/state-machines/FirstSave.tla` on the app's own code: AsksAboutEdits, "A leader is asked which words of a new song
/// to keep only when they changed the song after its first save left", OthersKept and LastWordsReach. An edit that meets another leader's
/// change is asked about: `SyncSaveTests.testAnEditMadeAfterTheAppGaveUpAsksWhenTheStoredSongHasMovedOn`.
@MainActor
final class SongEditAfterTimeoutTests: SyncTestCase {
    private let id = "BBBBBBBB-0000-4000-8000-000000000001"
    private var post: String { "POST churches/\(church)/songs" }
    private var put: String { "PUT churches/\(church)/songs/\(id)" }
    private let typed = Song(
        id: "typed-holy", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: ["Public domain"], chordPro: "{title: Holy}\n[D]Holy")

    /// The one song the server holds, in the live server's shape.
    private final class StoredSong {
        var fields: [String: Any]?
        var json: String { fields.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) } ?? "" }
        var chart: String? { fields?["chordpro"] as? String }
        var version: Int { fields?["version"] as? Int ?? 0 }

        func store(_ json: String) { fields = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] }

        /// Another leader, who has the song from the server, changes its chart there.
        func anotherLeaderSaves(_ chart: String) {
            let next = version + 1
            fields?["chordpro"] = chart
            fields?["version"] = next
        }
    }

    /// A leader's phone against the backend's `createSong`, which answers a repeated first save with the song it holds, and `updateSong`,
    /// which answers a change on an older version 409.
    private func leader() async -> (Store, SyncEngine, StoredSong) {
        let server = StoredSong()
        let (store, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(server.json)]}"#)
        }
        SyncStub.routes[post] = { [id] body in
            if server.fields == nil { server.store(storedSong(from: body, id: id)) }
            return (200, server.json)
        }
        SyncStub.routes[put] = { [id] body in
            let base = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["baseVersion"] as? Int
            guard base == server.version else { return (409, #"{"message":"The song changed on the server","server":\#(server.json)}"#) }
            server.store(storedSong(from: body, id: id, version: server.version + 1))
            return (200, server.json)
        }
        await engine.syncNow()
        return (store, engine, server)
    }

    /// The leader types a song, the server stores it, and its answer never reaches the phone.
    private func typeWithALostAnswer(_ store: Store, _ engine: SyncEngine, _ server: StoredSong) async {
        SyncStub.lostAnswers = [post]
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the answer never came")
        XCTAssertEqual(server.chart, typed.chordPro, "and the server has the song")
    }

    private func save(_ chart: String, _ store: Store) {
        var mine = store.song(typed.id)!
        mine.chordPro = chart
        store.saveEdited(mine)
    }

    func testASongNobodyEditedHereTakesAnotherLeadersWordsWithoutAsking() async {
        let (store, engine, server) = await leader()
        await typeWithALostAnswer(store, engine, server)
        let theirs = "{title: Holy}\n[D]Holy theirs"
        server.anotherLeaderSaves(theirs)
        await engine.syncNow()
        XCTAssertEqual(store.conflicts.map(\.theirs.chordPro), [], "nobody edited the song here, so there is nothing to ask")
        XCTAssertEqual(store.song(id)?.chordPro, theirs, "this phone shows the other leader's words")
        XCTAssertEqual(server.chart, theirs, "and the church keeps them")
        XCTAssertFalse(SyncStub.log.contains { $0.key == put }, "the old words are not sent")
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.state.customSongs.map(\.id), [id], "the song is there once")
    }

    func testAnEditMadeHereIsStillAskedAboutAfterTheAppWasClosed() async {
        let (closed, engine, server) = await leader()
        await typeWithALostAnswer(closed, engine, server)
        let mine = "{title: Holy}\n[G]Holy mine"
        let theirs = "{title: Holy}\n[D]Holy theirs"
        save(mine, closed)
        server.anotherLeaderSaves(theirs)
        let (store, _, reopened) = await device(at: dir)
        await reopened.syncNow()
        XCTAssertEqual(store.conflicts.map(\.mine.chordPro), [mine], "the leader's edit is in the question")
        XCTAssertEqual(store.conflicts.map(\.theirs.chordPro), [theirs])
        XCTAssertEqual(server.chart, theirs, "nothing replaces the other leader's words unasked")
    }

    /// A first save an earlier version of the app started says nothing about an edit made since, so the leader is asked, as that version did.
    func testAFirstSaveStartedByAnEarlierVersionNeverCountsAsUnedited() throws {
        let words = Store(directory: dir).state.songBody(typed, baseVersion: nil)
        let earlier = try JSONDecoder().decode(FirstSave.self, from: Data(#"{"kind":"song","key":"k"}"#.utf8))
        let sentAgain = try XCTUnwrap(FirstSave.after(.start(.song, key: "k", song: words), from: earlier))
        XCTAssertFalse(sentAgain.isUnedited(words))
    }

    /// The first save may go again with newer words before it arrives, so going back to the earlier words is an edit like any other.
    func testWordsPutBackAfterALostRepeatStillReachTheServer() async {
        let (store, engine, server) = await leader()
        let stored = SyncStub.routes[post]
        SyncStub.routes[post] = { _ in (503, "") }
        store.add(typed)
        await engine.syncNow()
        let second = "{title: Holy}\n[G]Holy second"
        save(second, store)
        SyncStub.routes[post] = stored
        SyncStub.lostAnswers = [post]
        await engine.syncNow()
        XCTAssertEqual(server.chart, second, "the repeat reached the server, and its answer was lost")
        save(typed.chordPro, store)
        await engine.syncNow()
        XCTAssertEqual(server.chart, typed.chordPro)
        XCTAssertEqual(store.song(id)?.chordPro, typed.chordPro)
        XCTAssertEqual(store.conflicts.count, 0, "nobody else changed the song")
        XCTAssertEqual(store.outbox, [])
    }
}
