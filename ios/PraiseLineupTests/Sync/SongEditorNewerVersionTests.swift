import XCTest

@testable import Domain
@testable import PraiseLineup

/// The song editor never replaces a teammate's newer version without asking (issue #1347; SongSync's NoUnseenOverwrite,
/// proofs/tla/SongSync.tla). Each test makes the calls `SongEditorScreen` makes: it opens the editor on the song as it stands,
/// and saves against the song as it stands at Save.
@MainActor
final class SongEditorNewerVersionTests: SyncTestCase {
    /// The server's one song, as the backend's `updateSong` answers: a save on an older version is a 409 with the stored song.
    private final class SongServer {
        var version = 1
        var words = "[D]Holy"
        var title = "Holy"
        /// The whole chart the last accepted save sent, which the server keeps as it came.
        var chart: String?
        var saves: [(base: Int, words: String)] = []
    }

    private func song(_ server: SongServer) -> String {
        songJSON.replacingOccurrences(of: #""version":1"#, with: #""version":\#(server.version)"#)
            .replacingOccurrences(of: #""chordpro":"{title: Holy}\n[D]Holy""#, with: #""chordpro":\#(json(server.chart ?? "{title: Holy}\n\(server.words)"))"#)
            .replacingOccurrences(of: #""title":"Holy""#, with: #""title":"\#(server.title)""#)
    }

    private func json(_ text: String) -> String { String(decoding: try! JSONEncoder().encode(text), as: UTF8.self) }

    private func changes(_ server: SongServer) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(song(server))]}"#
    }

    /// The last line of a chart: what these tests change.
    private func words(_ chart: String?) -> String? { chart?.split(separator: "\n").last.map(String.init) }

    private func leader(_ server: SongServer) async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changes(server))
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(server)) }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { body in
            let json = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let base = json["baseVersion"] as! Int
            let sent = self.words(json["chordpro"] as? String)!
            server.saves.append((base, sent))
            let stale = base != server.version
            if !stale {
                server.version += 1
                server.words = sent
                server.chart = json["chordpro"] as? String
            }
            let answer = self.song(server)
            return stale ? (409, #"{"message":"The song changed on the server","server":\#(answer)}"#) : (200, answer)
        }
        return (store, engine)
    }

    private func open(_ store: Store) -> (SongEditorOpening, SongEditorDraft) {
        let existing = store.song(song)!
        return (store.editorOpening(existing), SongEditorDraft(song: existing))
    }

    private func save(_ draft: SongEditorDraft, _ opening: SongEditorOpening, in store: Store) {
        store.saveFromEditor(draft.song(existing: store.song(song), id: song), openedOn: opening)
    }

    func testAnEditorOpenedBeforeATeammatesEditCameInDoesNotReplaceItUnasked() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        var (opening, draft) = open(store)
        server.version = 2
        server.words = "[D]Holy theirs"
        await engine.syncNow()
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy theirs", "the edit came in while the editor was open")
        draft.text = "[D]Holy mine"
        save(draft, opening, in: store)
        await engine.syncNow()
        XCTAssertEqual(server.words, "[D]Holy theirs", "the teammate's words are not replaced")
        XCTAssertEqual(store.conflicts.count, 1, "the person is asked")
        XCTAssertEqual(words(store.conflicts.first?.mine.chordPro), "[D]Holy mine", "the question holds what the person saved")
        XCTAssertEqual(words(store.conflicts.first?.theirs.chordPro), "[D]Holy theirs")
    }

    func testATeammatesNewTitleIsAskedAboutToo() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        var (opening, draft) = open(store)
        server.version = 2
        server.title = "Holy Forever"
        await engine.syncNow()
        draft.text = "[D]Holy mine"
        save(draft, opening, in: store)
        await engine.syncNow()
        XCTAssertTrue(server.saves.isEmpty, "nothing is sent over the teammate's title")
        XCTAssertEqual(store.conflicts.count, 1, "the person is asked")
    }

    func testSaveWithNothingTypedLeavesATeammatesNewerVersionWithoutAsking() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        let (opening, draft) = open(store)
        server.version = 2
        server.words = "[D]Holy theirs"
        await engine.syncNow()
        save(draft, opening, in: store)
        await engine.syncNow()
        XCTAssertTrue(server.saves.isEmpty, "the old words are not sent")
        XCTAssertEqual(words(store.song(song)?.chordPro), "[D]Holy theirs")
        XCTAssertTrue(store.conflicts.isEmpty, "there is nothing of the person's to ask about")
    }

    /// The editor was open while an earlier save was asked about: a teammate had archived the song. Brought back, it is a new song on the page
    /// under the editor, and its versions count from 1 again, up to the number the editor opened the removed song on.
    func testAnEditorOpenedOnARemovedSongAsksOverATeammatesChangeToTheSongBroughtBack() async throws {
        let server = SongServer()
        server.version = 2
        let (store, engine) = await leader(server)
        var earlier = SongEditorDraft(song: store.song(song)!)
        earlier.text = "[D]Holy earlier"
        store.saveEdited(earlier.song(existing: store.song(song), id: song))
        var (opening, draft) = open(store)
        server.version = 3
        let archived = song(server).replacingOccurrences(of: #""archived":false"#, with: #""archived":true"#)
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in
            (409, #"{"message":"The song changed on the server","server":\#(archived)}"#)
        }
        func only(_ song: String) -> String {
            #"{"notes":[],"serverTime":"2026-10-30T10:57:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(song)]}"#
        }
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, only(archived)) }
        await engine.syncNow()
        let question = try XCTUnwrap(store.conflicts.first)
        XCTAssertEqual(question.state, .songGone)
        let new = "BBBBBBBB-0000-4000-8000-000000000001"
        SyncStub.routes["POST churches/\(church)/songs"] = { body in (200, storedSong(from: body, id: new)) }
        store.resolve(question, choosing: .mine)
        await engine.syncNow()
        let teams = songJSON.replacingOccurrences(of: song, with: new).replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
            .replacingOccurrences(of: "[D]Holy", with: "[D]Holy theirs")
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, only(teams)) }
        await engine.syncNow()

        draft.text = "[D]Holy mine"
        store.saveFromEditor(draft.song(existing: store.song(new), id: new), openedOn: opening)
        XCTAssertEqual(store.conflicts.map(\.id), [new], "the person was not shown the teammate's words")
        XCTAssertEqual(words(store.song(new)?.chordPro), "[D]Holy theirs")
    }

    func testTheAnswerToThePersonsOwnSaveArrivingUnderTheEditorAsksNothing() async {
        let server = SongServer()
        let (store, engine) = await leader(server)
        var first = SongEditorDraft(song: store.song(song)!)
        first.text = "[D]Holy first"
        store.saveEdited(first.song(existing: store.song(song), id: song))
        var (opening, draft) = open(store)
        await engine.syncNow()
        XCTAssertEqual(server.version, 2, "the first save was answered while the editor was open")
        draft.text = "[D]Holy second"
        save(draft, opening, in: store)
        await engine.syncNow()
        XCTAssertEqual(server.words, "[D]Holy second")
        XCTAssertEqual(server.saves.map(\.base), [1, 2], "the second save is a change on the first")
        XCTAssertTrue(store.conflicts.isEmpty)
    }
}
