import PencilKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Sync tests for saves the phone gave up on: a song or a new Sunday sent once, lost to a timeout, and sent again.
@MainActor
final class SyncSaveTests: SyncTestCase {
    // MARK: A song save the phone gave up on

    private let firstChurchSong = "BBBBBBBB-0000-4000-8000-000000000001"
    private let songPost = "POST churches/E880D9ED-9385-4F35-9923-A58B20F4C554/songs"
    private let typed = Song(
        id: "typed-holy", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, credits: ["Public domain"], chordPro: "{title: Holy}\n[D]Holy")

    /// The server as the backend's `createSong` answers: one stored song for each `clientID`, and a save with no key is always a new song.
    /// Answers what each save sent.
    private func stubOneSongPerKey() -> () -> [[String: Any]] {
        nonisolated(unsafe) var sent: [[String: Any]] = []
        nonisolated(unsafe) var stored: [String: String] = [:]
        nonisolated(unsafe) var made = 0
        SyncStub.routes[songPost] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent.append(json)
            let key = json["clientID"] as? String ?? UUID().uuidString
            if stored[key] == nil {
                made += 1
                stored[key] = storedSong(from: body, id: "BBBBBBBB-0000-4000-8000-00000000000\(made)")
            }
            return (200, stored[key]!)
        }
        return { sent }
    }

    /// A leader whose church has no songs yet: the save this test sends is the first the server hears of.
    private func leaderWithNoSongs() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(
            changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        return (store, engine)
    }

    /// Intent (task PREB-32): "A song save the phone repeats after its 20-second timeout leaves one church song on the server, not two."
    /// The server stored the first send and its answer never came, so every try has to say it is the same save, after a relaunch too.
    func testASongSaveRepeatedAfterATimeoutCarriesItsKeyAndLeavesOneSong() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        SyncStub.lostAnswers = [songPost]
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the phone gave up on the answer")
        XCTAssertEqual(store.outbox, [.song(typed.id)], "and keeps the save to send again")
        let key = sent().first?["clientID"] as? String
        XCTAssertNotNil(UUID(uuidString: key ?? ""), "the first send carries a key that is not made from the title")
        XCTAssertEqual(Store(directory: dir).state.sync?.firstSaves[typed.id]?.key, key, "a relaunch sends the same save")

        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().map { $0["clientID"] as? String }, [key, key])
        XCTAssertEqual(store.state.customSongs.map(\.id), [firstChurchSong], "the one church song, under the server's id")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PUT") }, "nothing changed since the first save, so nothing more goes")
    }

    /// A local id comes from the title, so it names a new song again once the first has the server's id. That song is a new save.
    func testALaterSongWithTheSameLocalIDIsANewSongOnTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        store.add(typed)
        await engine.syncNow()
        var later = typed
        later.chordPro = "{title: Holy}\n[G]Another song called Holy"
        store.add(later)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(Set(sent().compactMap { $0["clientID"] as? String }).count, 2, "two saves carry two keys")
        XCTAssertEqual(store.state.customSongs.map(\.chordPro), [typed.chordPro, later.chordPro], "neither took the other's words")
    }

    /// Intent (task PREB-35): "keeps showing its chart after the server answers its first save". An open chart holds the local id, which
    /// leads to the church song until a later song with the same title takes that id. That song's chart then opens on its own words.
    func testALocalIDLeadsToItsChurchSongUntilALaterSongTakesIt() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSongPerKey()
        store.add(typed)
        XCTAssertEqual(store.currentSongID(typed.id), typed.id, "nothing has been renamed yet")
        await engine.syncNow()
        XCTAssertEqual(store.currentSongID(typed.id), firstChurchSong, "the open chart finds the church song")

        XCTAssertEqual(store.newSongID(ccli: nil, title: typed.title), typed.id, "the title's local id is free again")
        var later = typed
        later.chordPro = "{title: Holy}\n[G]Another song called Holy"
        store.add(later)
        XCTAssertEqual(store.currentSongID(typed.id), typed.id, "the later song's chart opens on the later song")
        await engine.syncNow()
        XCTAssertEqual(store.song(store.currentSongID(typed.id))?.chordPro, later.chordPro, "and follows it to its own church song")
    }

    /// An edit made after the phone gave up: the server answers the repeat with the older copy it stored, and that copy must not
    /// replace the edit. It reaches the server as a change on the version the first save made.
    func testAnEditMadeAfterTheAppGaveUpOnTheFirstSaveReachesTheOneSong() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSongPerKey()
        SyncStub.lostAnswers = [songPost]
        store.add(typed)
        await engine.syncNow()
        var edited = typed
        edited.bpm = 96
        store.saveEdited(edited)

        nonisolated(unsafe) var puts: [[String: Any]] = []
        let id = firstChurchSong
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            puts.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, storedSong(from: body, id: id, version: 2))
        }
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().count, 2)
        XCTAssertEqual(puts.first?["baseVersion"] as? Int, 1)
        XCTAssertEqual(puts.first?["tempo"] as? Int, 96)
        XCTAssertNil(puts.first?["clientID"], "the key belongs to the first save")
        XCTAssertEqual(store.song(id)?.bpm, 96, "the edit stays on the phone")
        XCTAssertEqual(store.state.customSongs.count, 1)
        XCTAssertEqual(store.state.sync?.songVersions[id], 2)
    }

    /// The same edit while another leader has already changed the stored song: nothing is overwritten, and the person is asked.
    func testAnEditMadeAfterTheAppGaveUpAsksWhenTheStoredSongHasMovedOn() async {
        let (store, engine) = await leaderWithNoSongs()
        SyncStub.lostAnswers = [songPost]
        let id = firstChurchSong
        SyncStub.routes[songPost] = { body in
            var json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            json["chordpro"] = "{title: Holy}\n[D]Holy theirs"
            return (200, storedSong(from: try! JSONSerialization.data(withJSONObject: json), id: id, version: 2))
        }
        store.add(typed)
        await engine.syncNow()
        var edited = typed
        edited.bpm = 96
        store.saveEdited(edited)

        let theirs = storedSong(from: try! JSONEncoder().encode(store.state.songBody(typed, baseVersion: nil)), id: id, version: 2).replacingOccurrences(
            of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            XCTAssertEqual((try! JSONSerialization.jsonObject(with: body) as! [String: Any])["baseVersion"] as? Int, 1)
            return (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        let conflict = store.conflicts.first
        XCTAssertEqual(conflict?.mine.bpm, 96)
        XCTAssertEqual(conflict?.theirs.chordPro.contains("Holy theirs"), true)
    }

    /// An edit made while the first save is on its way was left out of that request; the server's answer must not replace it either.
    func testAnEditMadeWhileTheFirstSaveIsOnItsWayReachesTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSongPerKey()
        let plain = SyncStub.routes[songPost]!
        let edit: @MainActor () -> Void = { [typed] in
            var edited = typed
            edited.bpm = 96
            store.saveEdited(edited)
        }
        SyncStub.routes[songPost] = { body in
            edit()
            return plain(body)
        }
        nonisolated(unsafe) var puts: [[String: Any]] = []
        let id = firstChurchSong
        SyncStub.routes["PUT churches/\(church)/songs/\(id)"] = { body in
            puts.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, storedSong(from: body, id: id, version: 2))
        }
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(puts.map { $0["tempo"] as? Int }, [96], "one change, carrying the edit")
        XCTAssertEqual(store.song(id)?.bpm, 96)
    }

    // MARK: A new Sunday's save the phone gave up on

    private let firstSunday = "AAAAAAAA-0000-4000-8000-000000000001"
    private let sundayPost = "POST churches/E880D9ED-9385-4F35-9923-A58B20F4C554/sundays"

    /// The server as the backend's `createSunday` answers: one stored Sunday for each `clientID`, and a save with no key is always a new Sunday.
    /// A `PATCH` changes the stored words, and `/changes` answers with them. Answers what each save sent.
    private func stubOneSundayPerKey() -> () -> [[String: Any]] {
        nonisolated(unsafe) var sent: [[String: Any]] = []
        nonisolated(unsafe) var stored: [String: String] = [:]
        nonisolated(unsafe) var made = 0
        let first = firstSunday
        SyncStub.routes[sundayPost] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            sent.append(json)
            let key = json["clientID"] as? String ?? UUID().uuidString
            if stored[key] == nil {
                made += 1
                stored[key] = storedSunday(from: body, id: "AAAAAAAA-0000-4000-8000-00000000000\(made)")
            }
            return (200, stored[key]!)
        }
        SyncStub.routes["PATCH churches/\(church)/sundays/\(first)"] = { body in
            let key = stored.keys.first!
            stored[key] = changedSunday(stored[key]!, by: body)
            return (200, stored[key]!)
        }
        SyncStub.routes["PUT churches/\(church)/sundays/\(first)/songs"] = { _ in (200, stored.values.first!) }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(stored.values.joined(separator: ","))],"readyMarks":[],"songs":[]}"#
            )
        }
        return { sent }
    }

    /// Intent (PLS-492 change 3, Outbox value): a new Sunday deleted after its first save reached the server but before the answer came is deleted
    /// on the server too, and does not come back with the next pull.
    func testASundayDeletedAfterALostFirstSaveAnswerIsDeletedOnTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSundayPerKey()
        SyncStub.lostAnswers = [sundayPost]
        let local = store.nextDate.id
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: local)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.sunday(local), .lineup(local)], "the answer was lost")
        store.removeService(local)
        XCTAssertEqual(store.outbox, [.sunday(local), .removeService(local)], "the first save goes on so the delete can follow it; the rest is dropped")
        SyncStub.routes["DELETE churches/E880D9ED-9385-4F35-9923-A58B20F4C554/sundays/\(firstSunday)"] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == "DELETE churches/E880D9ED-9385-4F35-9923-A58B20F4C554/sundays/\(firstSunday)" }.count, 1)
        XCTAssertEqual(store.outbox, [])
        XCTAssertNil(store.state.sync?.leavingSunday(local))
    }

    /// The same for a new group song.
    func testASongDeletedAfterALostFirstSaveAnswerIsDeletedOnTheServer() async {
        let (store, engine) = await leaderWithNoSongs()
        _ = stubOneSongPerKey()
        SyncStub.lostAnswers = [songPost]
        store.add(typed)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.song(typed.id)], "the answer was lost")
        store.removeSong(typed.id)
        XCTAssertEqual(store.outbox, [.song(typed.id), .removeSong(typed.id)], "the first save goes on so the delete can follow it")
        let path = "DELETE churches/E880D9ED-9385-4F35-9923-A58B20F4C554/songs/\(firstChurchSong)"
        SyncStub.routes[path] = { _ in (204, "") }
        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(SyncStub.log.filter { $0.key == path }.count, 1)
        XCTAssertEqual(store.outbox, [])
        XCTAssertFalse(store.state.customSongs.contains { $0.id == firstChurchSong }, "gone once the server has the delete")
    }

    /// Intent (task PREB-36): "A new Sunday's save that the phone repeats after its 20-second timeout leaves one Sunday on the server, not several."
    /// The server stored the first send and its answer never came, so every try has to say it is the same save, after a relaunch too.
    func testASundaySaveRepeatedAfterATimeoutCarriesItsKeyAndLeavesOneSunday() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSundayPerKey()
        SyncStub.lostAnswers = [sundayPost]
        let local = store.nextDate.id
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: local)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the phone gave up on the answer")
        XCTAssertEqual(store.outbox, [.sunday(local), .lineup(local)], "and keeps the save to send again")
        let key = sent().first?["clientID"] as? String
        XCTAssertNotNil(UUID(uuidString: key ?? ""), "the first send carries a key that is not made from the date")
        XCTAssertEqual(Store(directory: dir).state.sync?.firstSaves[local]?.key, key, "a relaunch sends the same save")

        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().map { $0["clientID"] as? String }, [key, key])
        XCTAssertEqual(store.state.services?.map(\.id), [firstSunday], "the one Sunday, under the server's id")
        XCTAssertEqual(store.state.sync?.firstSaves[local]?.key, nil, "the key is done once the server answers")
        XCTAssertEqual(store.lineup(for: firstSunday).scriptNote, "Pray first")
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PATCH") }, "nothing changed since the first save, so nothing more goes")
    }

    /// A note typed after the phone gave up: the server answers the repeat with the older copy it stored, and that copy must not replace
    /// the note. It reaches the server as a change on the one Sunday.
    func testAScriptNoteTypedAfterTheAppGaveUpOnTheFirstSundaySaveReachesTheOneSunday() async {
        let (store, engine) = await leaderWithNoSongs()
        let sent = stubOneSundayPerKey()
        SyncStub.lostAnswers = [sundayPost]
        let local = store.nextDate.id
        store.saveLineup(Lineup(), for: local)
        await engine.syncNow()
        store.saveLineup(Lineup(scriptNote: "Pray first"), for: local)

        SyncStub.log.removeAll()
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .idle)
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent().count, 2)
        let patches = SyncStub.log.filter { $0.key == "PATCH churches/\(church)/sundays/\(firstSunday)" }.map {
            try! JSONSerialization.jsonObject(with: $0.body) as! [String: Any]
        }
        XCTAssertEqual(patches.map { $0["scriptNote"] as? String }, ["Pray first"], "one change, carrying the note")
        XCTAssertNil(patches.first?["clientID"], "the key belongs to the first save")
        XCTAssertEqual(store.state.services?.map(\.id), [firstSunday])
        XCTAssertEqual(store.lineup(for: firstSunday).scriptNote, "Pray first", "the note stays on the phone through the pull")
    }

    func testStaleSongEditKeepsBothVersionsAsksAndSendsMineOnTheNewVersionWhenChosen() async {
        let (store, _, engine) = await signedIn()
        await engine.syncNow()
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n{copyright: Public domain}\n[D]Holy mine"
        store.saveEdited(mine)
        XCTAssertEqual(store.outbox, [.song(song)])
        let theirs = songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["baseVersion"] as? Int, 1)
            return (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(theirs)]}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "a conflict is answered, not retried")
        let conflict = try! XCTUnwrap(store.conflicts.first)
        XCTAssertTrue(conflict.mine.chordPro.contains("Holy mine"))
        XCTAssertTrue(conflict.theirs.chordPro.contains("Holy theirs"))
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy theirs"), "theirs is in the library while the person decides")
        XCTAssertEqual(store.revisions(of: song).count, 3, "my save, mine again after the clash, and theirs: nothing is lost")

        let saved = theirs.replacingOccurrences(of: #""version":2"#, with: #""version":3"#).replacingOccurrences(of: "Holy theirs", with: "Holy mine")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["baseVersion"] as? Int, 2, "mine is sent as a change on top of theirs")
            XCTAssertTrue((json["chordpro"] as! String).contains("Holy mine"))
            return (200, saved)
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(saved)]}"#)
        }
        store.resolve(conflict, choosing: .mine)
        await engine.syncNow()
        XCTAssertEqual(store.conflicts, [])
        XCTAssertEqual(store.outbox, [])
        XCTAssertTrue(store.song(song)!.chordPro.contains("Holy mine"))
        XCTAssertEqual(store.state.sync?.songVersions[song], 3)
    }

    func testAChangeTheServerRefusesIsDroppedAndTheRestOfTheQueueStillGoes() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        store.setReady(true, for: song)
        store.update(song) { $0.capo = 2 }
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (403, #"{"error":true,"reason":"Not allowed"}"#) }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            XCTAssertEqual(json["capo"] as? Int, 2)
            return (200, #"{"songID":"\#(self.song)","capo":2,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.lastRefusal, "Not allowed")
        XCTAssertEqual(engine.status.outcome, .idle)
    }

    /// Intent (PLS-7, the captain's answer): "No Pray button and no expiry anywhere". A post goes through the outbox and the local post
    /// becomes the server's; a Pray tap or Keep switch left in an outbox from before is dropped unsent. The answer is the live test
    /// server's for a post, which still carries keep, praying and prayingByMe for older builds.
    func testAPostGoesThroughTheOutboxAndAnOldPrayTapOrKeepSwitchIsDroppedUnsent() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        XCTAssertEqual(store.feed().count, 0, "the sample posts are gone once there is a church")
        SyncStub.offline = true
        let post = store.post(.post, body: "Pray for us")
        store.mutate {
            $0.sync?.move(.enqueue(.praying(post.id)))
            $0.sync?.move(.enqueue(.keep(post.id)))
        }
        XCTAssertEqual(store.outbox, [.post(post.id), .praying(post.id), .keep(post.id)])
        XCTAssertEqual(store.feed().map(\.body), ["Pray for us"])
        SyncStub.offline = false
        let server = "DDDDDDDD-0000-4000-8000-000000000001"
        let dto =
            #"{"pinned":false,"praying":0,"authorID":"\#(me)","authorName":"Anna Probe","teamID":"\#(team)","kind":"post","id":"\#(server)","prayingByMe":false,"body":"Pray for us","keep":false,"createdAt":"2026-10-30T10:55:56Z"}"#
        var sent: [[String: Any]] = []
        SyncStub.routes["POST churches/\(church)/teams/\(team)/posts"] = { body in
            sent.append(try! JSONSerialization.jsonObject(with: body) as! [String: Any])
            return (200, dto)
        }
        SyncStub.routes["GET churches/\(church)/teams/\(team)/posts"] = { _ in (200, "[\(dto)]") }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(sent.map { $0["kind"] as? String }, ["post"])
        XCTAssertEqual(sent.first.map { Set($0.keys) }, ["kind", "body", "clientID"], "no keep or verse goes with a post")
        let keys = SyncStub.log.map(\.key)
        XCTAssertFalse(keys.contains { $0.contains("praying") || $0.hasPrefix("PATCH") }, "\(keys)")
        XCTAssertEqual(store.feed().map(\.id), [server])
        XCTAssertEqual(store.feed().first?.kind, .post)
    }

    /// Intent (PREB-25): "When the server ends a person's session while This Sunday is on screen and their church has no Sunday saved,
    /// the app goes back to Welcome without crashing." This Sunday reads the first service while the app changes over to Welcome.
    func testASessionEndedWithNoSundaySavedShowsFirstRunAndStillHasASundayToRead() async {
        let (store, account, engine) = await signedIn(
            role: "member", changes: #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[]}"#)
        await engine.syncNow()
        XCTAssertEqual(store.state.services, [], "the church has no Sunday, and that is what is saved")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (401, #"{"error":true,"reason":"Unauthorized"}"#) }
        await engine.syncNow()
        XCTAssertFalse(account.isSignedIn)
        XCTAssertNil(store.identity, "first run shows")
        XCTAssertFalse(store.services.isEmpty, "This Sunday still has a service to read")
    }

    func testWithoutAChurchNothingIsQueuedAndTheSampleChurchWorksAsBefore() {
        let store = Store(directory: dir, reset: true)
        store.setReady(true, for: "holy")
        store.update("holy") { $0.capo = 1 }
        XCTAssertEqual(store.outbox, [])
        XCTAssertEqual(store.nextDate.id, SampleGroup.schedule[0].id)
        XCTAssertEqual(store.lineup.count, 5)
    }

    func testCaseOnlyRenameOfAPersonIsAllowedWhenExcludingTheirCurrentName() async {
        let (store, account, engine) = await signedIn(changes: changesWithPeople())
        await engine.syncNow()
        XCTAssertEqual(store.peopleWithoutApp.map(\.displayName), ["Maya Keys", "Sam Drums"])
        // Before the fix: canAddPerson("Maya Keys", excluding: "maya keys") would return false because
        // both lowercase to "maya keys", and the duplicate check would reject it.
        // After the fix: canAddPerson checks $0.lowercased() != excludingLower to exclude the old name.
        // So renaming "maya keys" to "Maya Keys" (case-only) is allowed.
        XCTAssertTrue(
            store.canAddPerson("Maya Keys", excluding: "maya keys"),
            "case-only rename to capitalized should be allowed when excluding the old lowercase version")
        XCTAssertTrue(
            store.canAddPerson("MAYA KEYS", excluding: "maya keys"), "case-only rename to uppercase should be allowed when excluding the old lowercase version")
        // Without the excluding parameter, the name is blocked because it matches an existing person.
        XCTAssertFalse(store.canAddPerson("Maya Keys"), "name matching existing person should be blocked when not excluding")
        XCTAssertFalse(store.canAddPerson("Sam Drums"), "name of existing person should be blocked")
    }

    /// A post for a group the server has no team for is refused in the words of its kind: a band is never told of a team.
    func testAPostForAGroupWithNoTeamSaysSoInTheGroupsWords() async throws {
        for (kind, words) in [("church", "This church has no team yet."), ("band", "This band is not set up for posts and dates yet.")] {
            SyncStub.reset()
            stubChurch()
            SyncStub.routes["GET churches"] = { _ in
                (200, #"[{"name":"Probe","id":"\#(self.church)","role":"church_admin","country":"NL","kind":"\#(kind)"}]"#)
            }
            SyncStub.routes["GET churches/\(church)/teams"] = { _ in (200, "[]") }
            let (store, _, engine) = await device(at: dir.appendingPathComponent(kind))
            await engine.syncNow()
            let post = store.post(.post, body: "Pray for us")
            await engine.syncNow()
            XCTAssertEqual(store.post(post.id)?.deliveryState.refusal, words, kind)
        }
    }

    // MARK: A refusal (PLS-492 Sync fixes)

    /// Intent (PLS-492, refused-change): "After the server refuses a change, the phone shows what the team sees, and Settings keeps saying a
    /// change was not taken." The refused round's pull reads the whole group, a change queued afterwards keeps the line, and a round that ends
    /// with nothing refused takes it away.
    func testARefusedChangeMakesTheNextPullReadTheWholeGroupAndTheLineStaysUntilACleanRound() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        XCTAssertNotNil(store.since)
        store.setReady(true, for: song)
        SyncStub.routes["PUT churches/\(church)/sundays/\(sunday)/songs/\(lineupSong)/ready"] = { _ in (403, #"{"error":true,"reason":"Not allowed"}"#) }
        await engine.syncNow()
        XCTAssertEqual(store.lastRefusal, "Not allowed")
        let pulls = SyncStub.log.filter { $0.key == "GET churches/\(church)/changes" }
        XCTAssertNil(pulls.last?.query, "the refused round read the whole group, not only what changed since the last pull")
        store.update(song) { $0.capo = 2 }
        XCTAssertEqual(store.lastRefusal, "Not allowed", "a change queued afterwards does not hide the line")
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { _ in
            (200, #"{"songID":"\#(self.song)","capo":2,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true}"#)
        }
        await engine.syncNow()
        XCTAssertNil(store.lastRefusal, "a round with nothing refused takes the line away")
    }

    /// Intent (PLS-492, refused-change): a change queued by someone who is no longer a leader is refused with the line, not finished as sent.
    func testASongChangeQueuedByANonLeaderIsRefusedNotFinishedAsSent() async {
        let (store, _, engine) = await signedIn(role: "member")
        await engine.syncNow()
        store.mutate { $0.sync?.move(.enqueue(.song(song))) }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [])
        XCTAssertNotNil(store.lastRefusal)
        XCTAssertFalse(SyncStub.log.contains { $0.key.hasPrefix("PUT churches/\(church)/songs") || $0.key.hasPrefix("POST churches/\(church)/songs") })
    }
}
