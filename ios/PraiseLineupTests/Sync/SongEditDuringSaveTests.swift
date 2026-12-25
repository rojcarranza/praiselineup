import XCTest

@testable import Domain
@testable import PraiseLineup

/// A leader saves a song again while its first save is on its way: neither answer of that save may put the first words back (issue #1345:
/// an accepted save) or offer them as the leader's version (issue #1346: a refused one). The rules are SongSync's LastWordsStay and
/// AskHoldsLastWords (docs/state-machines/SongSync.tla).
@MainActor
final class SongEditDuringSaveTests: SyncTestCase {
    /// The server's one song, as the backend's `updateSong` answers: a save on an older version is a 409 with the stored song.
    private final class SongServer {
        var version = 1
        var words = "[D]Holy"
        var saves = 0
    }

    private func song(_ server: SongServer) -> String {
        songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":\#(server.version)"#)
            .replacingOccurrences(of: "[D]Holy", with: server.words)
    }

    private func changes(_ server: SongServer) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(song(server))]}"#
    }

    /// The last line of a chart: what these tests change.
    private func words(_ chart: String?) -> String? { chart?.split(separator: "\n").last.map(String.init) }

    /// `duringFirstSave` runs while the first save is on its way to the server.
    private func leader(_ server: SongServer, duringFirstSave: @escaping @MainActor (Store) -> Void) async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changes(server))
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(server)) }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            server.saves += 1
            let stale = json["baseVersion"] as! Int != server.version
            if !stale {
                server.version += 1
                server.words = self.words(json["chordpro"] as? String)!
            }
            let answer = self.song(server)
            if server.saves == 1 { duringFirstSave(store) }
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
        XCTAssertEqual(server.saves, 1, "nothing more is sent until the leader picks")
    }
}
