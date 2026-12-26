import XCTest

@testable import Domain
@testable import PraiseLineup

/// A leader's song save that is still on its way, or whose answer was lost. Saving again meanwhile, neither answer of the first save may
/// put its words back (issue #1345: an accepted save) or offer them as the leader's version (issue #1346: a refused one). After a lost
/// answer, the server's refusal of the repeat never makes the app ask the leader about their own edit (issue #1348). The rules are
/// SongSync's LastWordsStay, AskHoldsLastWords and AsksAboutOthers (docs/state-machines/SongSync.tla).
@MainActor
final class SongEditDuringSaveTests: SyncTestCase {
    /// The server's one song, as the backend's `updateSong` answers: a save on an older version is a 409 with the stored song.
    private final class SongServer {
        var version = 1
        var words = "[D]Holy"
        var archived = false
        /// The dates the server lists, as one JSON list.
        var sundays = "[]"
        /// The version each save it was sent is a change on.
        var saves: [Int] = []
    }

    private func song(_ server: SongServer) -> String {
        songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":\#(server.version)"#)
            .replacingOccurrences(of: "[D]Holy", with: server.words)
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
                server.words = self.words(json["chordpro"] as? String)!
                server.archived = json["archived"] as? Bool ?? false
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
}
