import XCTest

@testable import Domain
@testable import PraiseLineup

/// Whose words the church and the phone hold once a new song's first save has lost its answer, and whether the leader is asked. Each test
/// plays an order of `proofs/tla/FirstSave.tla` on the app's own code: AsksAboutEdits, "A leader is asked which words of a new song
/// to keep only when they changed the song after its first save left", OthersKept and LastWordsReach. An edit that meets another leader's
/// change is asked about: `SyncSaveTests.testAnEditMadeAfterTheAppGaveUpAsksWhenTheStoredSongHasMovedOn`. A removal made before the answer
/// came is RemovalReaches: "A new song a setlist uses, removed on the phone, is out of the library on the phone and on the server once nothing
/// waits" (issue #1405).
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
        var archived: Bool? { fields?["archived"] as? Bool }
        /// The songs on the setlist of the server's one date.
        var setlist: [String] = []
        var version: Int { fields?["version"] as? Int ?? 0 }

        func store(_ json: String) { fields = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] }

        /// Another leader, who has the song from the server, changes its chart there.
        func anotherLeaderSaves(_ chart: String) {
            let next = version + 1
            fields?["chordpro"] = chart
            fields?["version"] = next
        }
    }

    /// The server's one date, with the songs its setlist holds.
    private func date(_ server: StoredSong) -> String {
        let songs = server.setlist.map {
            #"{"notes":"","tempo":92,"songID":"\#($0)","id":"\#(lineupSong)","links":[],"key":"D","arrangement":[],"position":0,"timeSignature":"4\/4"}"#
        }
        return
            #"{"notes":"","roles":[],"teamID":"\#(team)","id":"\#(sunday)","title":"","serviceAt":"2036-11-08T09:00:00Z","scriptNote":"","songs":[\#(songs.joined(separator: ","))]}"#
    }

    /// A leader's phone against the backend's `createSong`, which answers a repeated first save with the song it holds, and `updateSong`,
    /// which answers a change on an older version 409.
    private func leader() async -> (Store, SyncEngine, StoredSong) {
        let server = StoredSong()
        let (store, _, engine) = await signedIn(role: "leader")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(self.date(server))],"readyMarks":[],"songs":[\#(server.json)]}"#
            )
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs"] = { body in
            let sent = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["songs"] as! [[String: Any]]
            server.setlist = sent.map { $0["songID"] as! String }
            return (200, self.date(server))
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
        let theirs = "{title: Holy}\n{copyright: Public domain}\n[D]Holy theirs"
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
        let mine = "{title: Holy}\n{copyright: Public domain}\n[G]Holy mine"
        let theirs = "{title: Holy}\n{copyright: Public domain}\n[D]Holy theirs"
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
        let second = "{title: Holy}\n{copyright: Public domain}\n[G]Holy second"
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

    /// Makes the church refuse new songs while `refuses` says so, and keeps the key each send carried.
    private final class FirstSaves {
        var keys: [String] = []
        var refuses = false
    }

    private func countFirstSaves() -> FirstSaves {
        let sends = FirstSaves()
        let stored = SyncStub.routes[post]!
        SyncStub.routes[post] = { body in
            sends.keys.append((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["clientID"] as! String)
            return sends.refuses ? (403, #"{"error":true,"reason":"Only a leader can do this."}"#) : stored(body)
        }
        return sends
    }

    /// R1, "A new song, date or event is made once on the server, however often the phone sends it" (docs/ARCHITECTURE.md), in the order
    /// `proofs/tla/FirstSaves-broken-refusal-forgets-key.cfg` shows: the server knows a repeat only by its key.
    func testASongRefusedWhenItWasSentAgainKeepsItsKeyForTheNextEdit() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        await typeWithALostAnswer(store, engine, server)
        sends.refuses = true
        await engine.syncNow()
        sends.refuses = false
        let edited = "{title: Holy}\n{copyright: Public domain}\n[G]Holy edited"
        save(edited, store)
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 3, "lost, refused, then sent with the edit")
        XCTAssertEqual(Set(sends.keys).count, 1, "all three are one save, so the server makes one song")
        XCTAssertEqual(server.chart, edited)
        XCTAssertEqual(store.state.customSongs.map(\.id), [id], "the song is there once")
        XCTAssertEqual(store.outbox, [])
    }

    /// The same rule when the phone refuses the repeat itself: a person who leads no more sends no song.
    func testASongThePhoneRefusedToSendAgainKeepsItsKeyForTheNextEdit() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        await typeWithALostAnswer(store, engine, server)
        store.mutate { $0.account?.church?.role = .member }
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 1, "the phone sent nothing")
        XCTAssertNotNil(store.lastRefusal)
        store.mutate { $0.account?.church?.role = .leader }
        let edited = "{title: Holy}\n{copyright: Public domain}\n[G]Holy edited"
        save(edited, store)
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 2, "lost, then sent with the edit")
        XCTAssertEqual(Set(sends.keys).count, 1, "both are one save, so the server makes one song")
        XCTAssertEqual(server.chart, edited)
        XCTAssertEqual(store.state.customSongs.map(\.id), [id], "the song is there once")
    }

    /// Review finding: after a refusal the church's copy stands beside this phone's, and deleting this phone's leaves the church's alone.
    func testDeletingARefusedSongLeavesTheCopyTheServerHolds() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        await typeWithALostAnswer(store, engine, server)
        sends.refuses = true
        await engine.syncNow()
        sends.refuses = false
        XCTAssertEqual(Set(store.state.customSongs.map(\.id)), [typed.id, id], "the church's copy came beside the refused one")
        XCTAssertEqual(store.removeSong(typed.id), false)
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 2, "nothing is sent for the refused song")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("DELETE") })
        XCTAssertEqual(store.state.customSongs.map(\.id), [id], "the church's copy stays")
        XCTAssertEqual(store.outbox, [])
    }

    /// Review finding: a new song's id comes from its title, so the next song of that title must not go as the save of the deleted one.
    func testASongTypedAgainAfterARefusedDeleteIsANewSave() async {
        let (store, engine, server) = await leader()
        let sends = countFirstSaves()
        await typeWithALostAnswer(store, engine, server)
        XCTAssertEqual(store.removeSong(typed.id), false)
        sends.refuses = true
        await engine.syncNow()
        sends.refuses = false
        XCTAssertNil(store.song(typed.id), "the deleted song left this phone")
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(sends.keys.count, 3, "lost, refused, then the new song")
        XCTAssertNotEqual(sends.keys.last, sends.keys.first, "the new song is a save of its own")
    }

    // MARK: A removal before the first save is answered

    private func putOnTheSetlist(_ store: Store) {
        store.saveLineup(Lineup(entries: [LineupEntry(songID: typed.id)]), for: sunday)
    }

    private func expectOutOfTheLibrary(_ store: Store, _ server: StoredSong, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(server.archived, true, "the song leaves the team's library", file: file, line: line)
        XCTAssertFalse(store.librarySongs.contains { $0.song.title == typed.title }, "the leader's library does not list it", file: file, line: line)
        XCTAssertEqual(server.setlist, [id], "the setlist keeps the song", file: file, line: line)
        XCTAssertEqual(store.song(id)?.chordPro, typed.chordPro, "and plays it on this phone", file: file, line: line)
        XCTAssertEqual(server.chart, typed.chordPro, file: file, line: line)
        XCTAssertEqual(store.conflicts.count, 0, "nobody else changed the song", file: file, line: line)
        XCTAssertEqual(store.outbox, [], file: file, line: line)
    }

    func testASongASetlistUsesRemovedAfterALostAnswerStaysOutOfTheLibrary() async {
        let (store, engine, server) = await leader()
        await typeWithALostAnswer(store, engine, server)
        putOnTheSetlist(store)
        XCTAssertEqual(store.removeSong(typed.id), true, "a setlist uses the song, so it is archived")
        await engine.syncNow()
        expectOutOfTheLibrary(store, server)
    }

    func testASongASetlistUsesRemovedWhileItsFirstSaveIsOnItsWayStaysOutOfTheLibrary() async {
        let (store, engine, server) = await leader()
        let stored = SyncStub.routes[post]!
        SyncStub.routes[post] = { [typed] body in
            let answer = stored(body)
            XCTAssertEqual(store.removeSong(typed.id), true)
            return answer
        }
        store.add(typed)
        putOnTheSetlist(store)
        await engine.syncNow()
        expectOutOfTheLibrary(store, server)
    }
}
