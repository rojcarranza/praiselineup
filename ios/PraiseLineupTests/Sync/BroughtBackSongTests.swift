import PencilKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent: "Bring mine back on a removed song gives the new song the person's chord marks, added chords, notes and drawings of the old one."
/// The song editor's Save as a new song saves the same removed song again, so it gives them too. What comes along starts private, since a
/// note or drawing is "shown to nobody else until its author shares it with the group" (docs/ARCHITECTURE.md, R18).
@MainActor
final class BroughtBackSongTests: SyncTestCase {
    private let created = "BBBBBBBB-0000-4000-8000-000000000001"
    private let mark = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", word: "Holy holy", kind: .play("Dsus4"))
    private let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 5, chord: "A", word: "holy")
    private let pen: InkGroup = {
        let points = [CGPoint(x: 1, y: 1), CGPoint(x: 3, y: 3)].map {
            PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let drawing = PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))])
        return InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: drawing.dataRepresentation())
    }()

    private enum Removal: String, CaseIterable {
        case deleted = #""archived":false,"deletedAt":"2026-10-30T10:57:00Z""#
        case archived = #""archived":true"#
    }

    private var teamSong: String { songJSON.replacingOccurrences(of: "[D]Holy", with: "[D]Holy holy") }

    private func changes(_ songs: String...) -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[],"sundays":[],"readyMarks":[],"songs":[\#(songs.joined(separator: ","))]}"#
    }

    /// Answers a new song's save, and settings and notes on `ids`, as the server does: with what it was sent, under its own ids.
    private func stubSongs(_ ids: [String]) {
        nonisolated(unsafe) var made = 0
        func answer(_ body: Data, _ more: [String: Any]) -> String {
            let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            return String(decoding: try! JSONSerialization.data(withJSONObject: more.merging(sent) { $1 }), as: UTF8.self)
        }
        SyncStub.routes["POST churches/\(church)/songs"] = { body in (200, storedSong(from: body, id: self.created)) }
        for id in ids {
            SyncStub.routes["PUT churches/\(church)/songs/\(id)/prefs"] = { body in (200, answer(body, ["songID": id, "lyricsOnly": false])) }
            SyncStub.routes["GET churches/\(church)/songs/\(id)/notes"] = { _ in (200, "[]") }
            SyncStub.routes["POST churches/\(church)/songs/\(id)/notes"] = { body in
                made += 1
                return (200, answer(body, ["id": "DDDDDDDD-0000-4000-8000-00000000000\(made)", "songID": id, "authorID": self.me]))
            }
        }
    }

    private func putMyPart(on id: String, in store: Store) {
        store.setMarks([mark], for: id)
        store.setAddedChords([added], for: id)
        store.setLineNote("softly here", for: id, section: 0, line: 0)
        store.setInk([pen], for: id, key: "D", capo: 0, lyricsOnly: false)
    }

    /// A leader's phone whose server holds the song and everything the leader put on it.
    private func leader() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changes(teamSong))
        stubSongs([song, created])
        await engine.syncNow()
        putMyPart(on: song, in: store)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "the server holds what was put on the old song")
        return (store, engine)
    }

    private func remove(_ json: String, by removal: Removal, _ engine: SyncEngine) async {
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in
            (200, self.changes(json.replacingOccurrences(of: #""archived":false"#, with: removal.rawValue)))
        }
        await engine.syncNow()
        SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes()) }
    }

    private func assertHoldsMyPart(_ store: Store, _ id: String, _ way: String, line: UInt = #line) {
        XCTAssertEqual(store.marks(id), [mark], "marks, \(way)", line: line)
        XCTAssertEqual(store.addedChords(id), [added], "added chords, \(way)", line: line)
        XCTAssertEqual(store.lineNotes(id).map(\.text), ["softly here"], "notes, \(way)", line: line)
        XCTAssertEqual(store.inkLayers(id).flatMap(\.groups), [pen], "drawings, \(way)", line: line)
    }

    /// The round that saves the new song, and what the server heard in it.
    private func assertServerHearsOfTheNewSongOnly(_ engine: SyncEngine, _ way: String, line: UInt = #line) async {
        let heard = await requests { await engine.syncNow() }
        let sent = SyncStub.log.filter { !$0.key.hasPrefix("GET") }
        func words(_ key: String) -> [[String: Any]] {
            sent.filter { $0.key == key }.map { try! JSONSerialization.jsonObject(with: $0.body) as! [String: Any] }
        }
        XCTAssertFalse(heard.contains { $0.contains(song) }, "the removed song hears nothing, \(way): \(heard)", line: line)
        let prefs = words("PUT churches/\(church)/songs/\(created)/prefs")
        XCTAssertEqual((prefs.last?["chordMarks"] as? [Any])?.count, 1, "the mark goes to the server, \(way)", line: line)
        XCTAssertEqual((prefs.last?["addedChords"] as? [Any])?.count, 1, "the added chord goes to the server, \(way)", line: line)
        let notes = words("POST churches/\(church)/songs/\(created)/notes")
        XCTAssertEqual(notes.count, 2, "the note and the drawing go to the server, \(way)", line: line)
        XCTAssertEqual(notes.filter { $0["shared"] as? Bool == false }.count, 2, "private, \(way)", line: line)
    }

    func testBringMineBackGivesTheNewSongWhatIPutOnTheOldOne() async throws {
        for removal in Removal.allCases {
            let (store, engine) = await leader()
            var mine = store.song(song)!
            mine.chordPro += "\n[G]Mine"
            store.saveEdited(mine)
            let theirs = teamSong.replacingOccurrences(of: #""version":1"#, with: #""version":2"#)
                .replacingOccurrences(of: #""tempo":92"#, with: #""tempo":70"#)
            SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#) }
            SyncStub.routes["GET churches/\(church)/changes"] = { _ in (200, self.changes(theirs)) }
            await engine.syncNow()
            await remove(theirs, by: removal, engine)
            let question = try XCTUnwrap(store.conflicts.first)
            XCTAssertEqual(question.state, .songGone)

            store.resolve(question, choosing: .mine)
            await assertServerHearsOfTheNewSongOnly(engine, "\(removal)")
            assertHoldsMyPart(store, created, "\(removal)")
            assertHoldsMyPart(store, song, "the old song, which past dates may still play, \(removal)")
            try FileManager.default.removeItem(at: dir)
        }
    }

    func testTheEditorsSaveAsANewSongGivesItWhatIPutOnTheOldOne() async {
        let (store, engine) = await leader()
        let draft = SongEditorDraft(song: store.song(song)!)
        await remove(teamSong, by: .deleted, engine)
        XCTAssertNil(store.song(song), "the song left the library under the editor")

        store.saveAgain(draft.song(existing: nil, id: store.newSongID(ccli: draft.ccli, title: draft.title)), inPlaceOf: song)
        await assertServerHearsOfTheNewSongOnly(engine, "Save as a new song")
        assertHoldsMyPart(store, created, "Save as a new song")
    }

    /// The editor opened on a song the server had not answered yet, so it holds the id the phone made from the title, and the song saved again
    /// is given that same id.
    func testAnEditorOpenedBeforeTheFirstSaveWasAnsweredGivesItToo() async {
        let (store, _, engine) = await signedIn(changes: changes())
        stubSongs([created])
        await engine.syncNow()
        let typed = store.newSongID(ccli: nil, title: "Holy")
        store.saveEdited(Song(id: typed, title: "Holy", artist: "", key: "D", time: "4/4", bpm: 92, chordPro: "[D]Holy holy"))
        putMyPart(on: typed, in: store)
        let draft = SongEditorDraft(song: store.song(typed)!)
        await engine.syncNow()
        XCTAssertEqual(store.currentSongID(typed), created, "the first save was answered under the editor")
        await remove(teamSong.replacingOccurrences(of: song, with: created), by: .deleted, engine)

        let again = store.newSongID(ccli: draft.ccli, title: draft.title)
        XCTAssertEqual(again, typed)
        store.saveAgain(draft.song(existing: nil, id: again), inPlaceOf: typed)
        assertHoldsMyPart(store, again, "Save as a new song")
    }

    /// Every mix of what one person can hold on a song, and of what a teammate shared there.
    func testEveryMixOfWhatIPutOnTheOldSongComesAlongAndStartsPrivate() async throws {
        enum Held: CaseIterable { case nothing, unsent, sent, shared, gone }
        let (store, _, engine) = await signedIn(changes: changes(teamSong))
        await engine.syncNow()
        let library = store.state
        let removed = library.customSongs.first { $0.id == song }!
        let note = LineNote(section: 0, line: 0, text: "softly here")
        let layer = InkLayer(key: "E", capo: 2, lyricsOnly: false, groups: [pen])
        var mixes = 0
        for (marked, adds) in [(false, false), (false, true), (true, false), (true, true)] {
            for noted in Held.allCases {
                for drawn in Held.allCases {
                    for (teammate, archived) in [(false, false), (false, true), (true, false), (true, true)] {
                        mixes += 1
                        let mix = "marked \(marked), added \(adds), note \(noted), drawing \(drawn), teammate's \(teammate), archived \(archived)"
                        var state = library
                        var prefs = SongPrefs(key: "E", capo: 2)
                        prefs.marks = marked ? [mark] : nil
                        prefs.addedChords = adds ? [added] : nil
                        state.prefs[song] = prefs
                        var (myNote, myLayer) = (note, layer)
                        if noted != .unsent { myNote.noteID = "DDDDDDDD-0000-4000-8000-000000000001" }
                        if drawn != .unsent { myLayer.noteID = "DDDDDDDD-0000-4000-8000-000000000002" }
                        if noted == .shared { (myNote.shared, myNote.lineupSongID) = (true, lineupSong) }
                        if drawn == .shared { (myLayer.shared, myLayer.lineupSongID) = (true, lineupSong) }
                        if noted == .gone { myNote.deleted = true }
                        if drawn == .gone { myLayer.groups = [] }
                        state.lineNotes[song] = noted == .nothing ? nil : [myNote]
                        state.ink[song] = drawn == .nothing ? nil : [myLayer]
                        if teammate {
                            state.sharedLineNotes[song] = [LineNote(section: 0, line: 0, text: "louder", shared: true, author: "Daniel Bakker")]
                            state.sharedInk[song] = [InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [pen], shared: true, author: "Daniel Bakker")]
                        }
                        state.sync?.record(SongConflict(mine: removed, theirs: removed, theirsVersion: 1))
                        if archived { state.sync?.songDeleted(song) } else { state.customSongs.removeAll { $0.id == song } }
                        let before = state

                        XCTAssertEqual(state.resolve(songID: song, choosing: .mine, newID: "new"), "new", mix)
                        XCTAssertEqual(state.prefs["new"]?.marks ?? [], marked ? [mark] : [], mix)
                        XCTAssertEqual(state.prefs["new"]?.addedChords ?? [], adds ? [added] : [], mix)
                        XCTAssertEqual(state.prefs["new"]?.key, "E", "the key the drawing was made in, \(mix)")
                        XCTAssertEqual(state.prefs["new"]?.capo, 2, "the capo the drawing was made with, \(mix)")
                        XCTAssertEqual(state.lineNotes["new"] ?? [], [.unsent, .sent, .shared].contains(noted) ? [note] : [], mix)
                        XCTAssertEqual(state.ink["new"] ?? [], [.unsent, .sent, .shared].contains(drawn) ? [layer] : [], mix)
                        XCTAssertNil(state.sharedLineNotes["new"], mix)
                        XCTAssertNil(state.sharedInk["new"], mix)
                        XCTAssertEqual(state.lineNotes[song], before.lineNotes[song], mix)
                        XCTAssertEqual(state.ink[song], before.ink[song], mix)
                    }
                }
            }
        }
        XCTAssertEqual(mixes, 400)
    }
}
