import XCTest

@testable import Domain
@testable import PraiseLineup

/// A leader's song save that is still on its way, or whose answer was lost. Saving again meanwhile, neither answer of the first save may
/// put its words back (issue #1345: an accepted save) or offer them as the leader's version (issue #1346: a refused one). After a lost
/// answer, the server's refusal of the repeat never makes the app ask the leader about their own edit (issue #1348), and a song the leader
/// then removes leaves the team's library. A removal the server refuses over a teammate's change leaves their song on the phone (issue #1392).
/// The rules are SongSync's LastWordsStay, AskHoldsLastWords, AsksAboutOthers, RemovedSongLeaves and PhonesAgree (proofs/tla/SongSync.tla).
@MainActor
final class SongEditDuringSaveTests: SyncTestCase {
    /// The server's one song, as the backend's `updateSong` answers: a save on an older version is a 409 with the stored song.
    private final class SongServer {
        var version = 1
        /// Kept whole, as the backend keeps it: the app knows its own save again by the chart it sent.
        var chart = "{title: Holy}\n[D]Holy"
        /// The chart's last line: what these tests change.
        var words: String {
            get { chart.split(separator: "\n").last.map(String.init) ?? "" }
            set { chart = "{title: Holy}\n\(newValue)" }
        }
        var archived = false
        /// The dates the server lists, as one JSON list.
        var sundays = "[]"
        /// The version each save it was sent is a change on.
        var saves: [Int] = []
        /// Whether the answer to the save that takes the song out of the library is lost, once.
        var losesTheArchivesAnswer = false
    }

    private func song(_ server: SongServer) -> String {
        songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":\#(server.version)"#)
            .replacingOccurrences(of: #"{title: Holy}\n[D]Holy"#, with: server.chart.replacingOccurrences(of: "\n", with: #"\n"#))
            .replacingOccurrences(of: #""archived":false"#, with: #""archived":\#(server.archived)"#)
    }

    private func changes(_ server: SongServer) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":\#(server.sundays),"readyMarks":[],"songs":[\#(song(server))]}"#
    }

    /// The last line of a chart: what these tests change.
    private func words(_ chart: String?) -> String? { chart?.split(separator: "\n").last.map(String.init) }

    /// `duringFirstSave` runs while the first save is on its way to the server.
    private func leader(_ server: SongServer, duringFirstSave: @escaping @MainActor (Store) -> Void = { _ in }) async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changes(server))
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(server)) }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let base = json["baseVersion"] as! Int
            server.saves.append(base)
            let stale = base != server.version
            if !stale {
                server.version += 1
                server.chart = json["chordpro"] as! String
                server.archived = json["archived"] as? Bool ?? false
                if server.archived, server.losesTheArchivesAnswer {
                    server.losesTheArchivesAnswer = false
                    SyncStub.lostAnswers = ["PUT churches/\(self.church)/songs/\(self.song)"]
                }
            }
            let answer = self.song(server)
            if server.saves.count == 1 { duringFirstSave(store) }
            return stale ? (409, #"{"message":"The song changed on the server","server":\#(answer)}"#) : (200, answer)
        }
        return (store, engine)
    }

    private func edit(_ store: Store, _ words: String) {
        var mine = store.song(song)!
        mine.chordPro = "{title: Holy}\n\(words)"
        store.saveEdited(mine)
    }

    func testAnEditMadeWhileTheSameSongsSaveIsOnItsWayIsKept() async {
        let server = SongServer()
        let (store, engine) = await leader(server) { self.edit($0, "[D]Holy second") }
        edit(store, "[D]Holy first")
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy second", "the phone keeps the last words")
        XCTAssertEqual(server.words, "[D]Holy second", "and the server gets them")
        XCTAssertTrue(store.conflicts.isEmpty, "they go as a change on the version the first save made")
    }

    func testTheQuestionShowsTheEditMadeWhileTheRefusedSaveWasOnItsWay() async {
        let server = SongServer()
        let (store, engine) = await leader(server) { self.edit($0, "[D]Holy second") }
        server.version = 2
        server.words = "[D]Holy theirs"
        edit(store, "[D]Holy first")
        await engine.syncNow()
        await engine.syncNow()
        XCTAssertEqual(store.conflicts.count, 1)
        XCTAssertEqual(words(store.conflicts.first?.mine.chordPro), "[D]Holy second", "Use mine sends the last words, not the ones before")
        XCTAssertEqual(server.saves.count, 1, "nothing more is sent until the leader picks")
    }

    // MARK: A lost answer

    /// The leader saves `words`, the server stores them as version 2, and its answer never reaches the phone.
    private func saveWithALostAnswer(_ words: String, _ store: Store, _ engine: SyncEngine) async {
        SyncStub.lostAnswers = ["PUT churches/\(church)/songs/\(song)"]
        edit(store, words)
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the answer never came")
    }

    func testASongSaveWhoseAnswerWasLostNeverAsksAboutThePersonsOwnEdit() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        await engine.syncNow()
        XCTAssertEqual(server.saves, [1, 1], "the same save again")
        XCTAssertEqual(store.conflicts.map { words($0.theirs.chordPro) }, [], "nobody else changed the song")
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy mine")
        XCTAssertEqual(store.outbox, [], "nothing is left to send")
    }

    func testAnEditMadeAfterALostAnswerGoesOnWithoutAsking() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy first", store, engine)
        edit(store, "[D]Holy second")
        await engine.syncNow()
        XCTAssertEqual(store.conflicts.map { words($0.theirs.chordPro) }, [], "the server's newer version is the leader's own first save")
        XCTAssertEqual(server.words, "[D]Holy second", "the edit reaches the team")
        XCTAssertEqual(server.saves, [1, 1, 2], "as a change on the version the first save made")
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy second")
    }

    func testAnEditMadeAfterALostAnswerGoesOnWithoutAskingWhenTheAppWasClosedMeanwhile() async {
        let server = SongServer()
        let (closed, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy first", closed, engine)
        edit(closed, "[D]Holy second")
        let (store, _, reopened) = await device(at: dir)
        await reopened.syncNow()
        XCTAssertEqual(store.conflicts.map { words($0.theirs.chordPro) }, [], "the phone still knows the first save as its own")
        XCTAssertEqual(server.words, "[D]Holy second")
    }

    func testATeammatesEditAfterALostAnswerIsStillAskedAbout() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        server.version = 3
        server.words = "[D]Holy theirs"
        await engine.syncNow()
        XCTAssertEqual(store.conflicts.map { words($0.theirs.chordPro) }, ["[D]Holy theirs"], "somebody else changed the song")
        XCTAssertEqual(words(store.conflicts.first?.mine.chordPro), "[D]Holy mine")
        XCTAssertEqual(server.words, "[D]Holy theirs", "and nothing replaces their words unasked")
    }

    func testASongTakenOutOfTheLibraryAfterALostAnswerLeavesItForTheTeamToo() async {
        let server = SongServer()
        server.sundays = "[\(sundayJSON())]"
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        XCTAssertEqual(store.removeSong(song), true, "a date plays the song, so it is archived")
        await engine.syncNow()
        XCTAssertTrue(store.conflicts.isEmpty, "nobody else changed the song")
        XCTAssertTrue(server.archived, "the removal reaches the team, though the words are the ones the server already has")
        XCTAssertEqual(store.song(song)?.archived, true)
    }

    // MARK: A removal after a lost answer

    /// The server lists a date that plays the song and that this phone has not read, so it refuses the delete.
    private func addDateThePhoneHasNotRead(_ server: SongServer) {
        server.sundays = "[\(sundayJSON())]"
        SyncStub.routes["DELETE churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"A lineup uses this song"}"#) }
    }

    func testASongRemovedAfterALostAnswerLeavesTheTeamsLibraryWhenADateThePhoneHasNotReadPlaysIt() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        addDateThePhoneHasNotRead(server)
        XCTAssertEqual(store.removeSong(song), false, "the phone knows no date that plays it")
        await engine.syncNow()
        XCTAssertTrue(server.archived, "the song leaves the team's library")
        XCTAssertEqual(server.words, "[D]Holy mine", "and the date plays the leader's last words")
        XCTAssertNotEqual(store.song(song)?.archived, false, "it does not come back on the leader's phone")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "and the leader's library does not list it")
        XCTAssertTrue(store.conflicts.isEmpty, "nobody else changed the song")
        XCTAssertEqual(store.outbox, [], "nothing is left to send")
    }

    func testARemovalAfterALostAnswerCarriesTheEditMadeSinceWhenItsOwnAnswerIsLostToo() async {
        let server = SongServer()
        let (closed, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy first", closed, engine)
        edit(closed, "[D]Holy second")
        addDateThePhoneHasNotRead(server)
        closed.removeSong(song)
        server.losesTheArchivesAnswer = true
        await engine.syncNow()
        XCTAssertEqual(engine.status.outcome, .offline, "the server archived the song and its answer never came")
        let (store, _, reopened) = await device(at: dir)
        await reopened.syncNow()
        XCTAssertTrue(server.archived)
        XCTAssertEqual(server.words, "[D]Holy second", "the date plays the last words the leader saved")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "and the leader's library does not list it")
        XCTAssertEqual(store.outbox, [])
    }

    func testARemovalAfterALostAnswerNeverReplacesATeammatesEdit() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        server.version = 3
        server.words = "[D]Holy theirs"
        addDateThePhoneHasNotRead(server)
        store.removeSong(song)
        await engine.syncNow()
        XCTAssertEqual(server.words, "[D]Holy theirs", "the date plays the teammate's words")
        XCTAssertEqual(server.saves, [1, 1], "nothing is sent over their version")
    }

    func testASongRemovedWhileTheSaveThatLosesItsAnswerIsOnItsWayLeavesTheTeamsLibrary() async {
        let server = SongServer()
        let (store, engine) = await leader(server) { $0.removeSong(self.song) }
        addDateThePhoneHasNotRead(server)
        await saveWithALostAnswer("[D]Holy mine", store, engine)
        await engine.syncNow()
        XCTAssertTrue(server.archived, "the removal goes after the save")
        XCTAssertEqual(server.words, "[D]Holy mine")
        XCTAssertTrue(store.conflicts.isEmpty, "nobody else changed the song")
        XCTAssertEqual(store.outbox, [])
    }

    // MARK: A removal over a teammate's change

    /// The leader taps Remove while the pull that brings the teammate's change is on its way, so the phone skips their song and moves past it:
    /// asked for what changed since, the server then sends its dates and no song.
    private func removeWhileThePullBringsTheirs(_ server: SongServer, _ store: Store, _ engine: SyncEngine) async {
        let pull = "GET churches/\(church)/changes"
        var pulls = 0
        SyncStub.routes[pull] = { _ in
            pulls += 1
            if pulls == 1 { store.removeSong(self.song) }
            let whole = SyncStub.log.last { $0.key == pull }?.query?.contains("since=") != true
            let songs = pulls == 1 || whole ? self.song(server) : ""
            return (
                200,
                #"{"notes":[],"serverTime":"2026-10-30T10:55:55Z","prefs":[],"sundays":\#(server.sundays),"readyMarks":[],"songs":[\#(songs)]}"#
            )
        }
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [.removeSong(song)], "the removal waits for the next round")
    }

    func testARemovalRefusedOverATeammatesChangeShowsTheirSong() async throws {
        let server = SongServer()
        let (store, engine) = await leader(server)
        server.version = 2
        server.words = "[D]Holy theirs"
        await removeWhileThePullBringsTheirs(server, store, engine)
        addDateThePhoneHasNotRead(server)
        await engine.syncNow()
        XCTAssertFalse(server.archived, "the team still has the song")
        XCTAssertTrue(store.librarySongs.contains { $0.id == song }, "so the leader's library lists it")
        let shown = try XCTUnwrap(store.song(song), "the phone holds the song")
        XCTAssertEqual(words(shown.chordPro), "[D]Holy theirs")
        XCTAssertEqual(store.lastRefusal, "Holy changed on the server", "Settings says why the server did not take the removal")
        XCTAssertEqual(store.outbox, [])
        edit(store, "[D]Holy after")
        await engine.syncNow()
        XCTAssertEqual(server.words, "[D]Holy after", "the next edit is a change on the teammate's version")
        XCTAssertTrue(store.conflicts.isEmpty)
    }

    func testARemovalRefusedOverATeammatesRemovalKeepsTheChartForTheDateThatPlaysIt() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        server.version = 2
        server.words = "[D]Holy theirs"
        server.archived = true
        addDateThePhoneHasNotRead(server)
        await removeWhileThePullBringsTheirs(server, store, engine)
        await engine.syncNow()
        XCTAssertEqual(store.lineup(for: sunday).entries.map(\.songID), [song])
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy theirs", "the date plays the teammate's words")
        XCTAssertFalse(store.librarySongs.contains { $0.id == song }, "the song is out of the library, as both leaders asked")
        XCTAssertNil(store.lastRefusal, "nothing is left to say")
        XCTAssertEqual(store.outbox, [])
    }
}
