import ChordKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent: "When a song changed on the server while a person edited it, picking Use mine keeps the chord marks and added chords they had on
/// their own version, a mark on a chord the teammate changed included." Bring mine back and the song editor's Save as a new song put the same
/// version back, so they keep them too.
///
/// The teammate's chart is in the library while the question is up, and before it when an editor was open, so whatever matches marks to
/// that chart in between must not cost the person's version its own.
@MainActor
final class UseMineMarksTests: SyncTestCase {
    private let onD = ChordMark(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", word: "Holy holy", kind: .play("Dsus4"))
    private let onG = ChordMark(anchor: InkAnchor(section: 0, line: 1, segment: 0), chord: "G", word: "Lord God", kind: .strike)
    private let onC = ChordMark(anchor: InkAnchor(section: 0, line: 2, segment: 0), chord: "C", word: "Amen", kind: .hide)
    private let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: 5, chord: "Em", word: "holy")

    /// A teammate's version of the song, and what is left of the marks and the added chord on it.
    private struct Theirs {
        let name: String
        let chart: String
        var key = "D"
        let left: MyChords
    }

    private var teammates: [Theirs] {
        let (gFirst, dSecond, gThird) = (moved(onG, to: 0), moved(onD, to: 1), moved(onG, to: 2))
        var addedSecond = added
        addedSecond.lineIndex = 1
        return [
            Theirs(name: "the marked chord changed", chart: #"[A]Holy holy\n[G]Lord God"#, left: MyChords(marks: [onG], added: [added])),
            Theirs(name: "another key", chart: #"[E]Holy holy\n[A]Lord God"#, key: "E", left: MyChords(added: [added])),
            Theirs(name: "a line put in front", chart: #"[G]Sing\n[D]Holy holy\n[G]Lord God"#, left: MyChords(marks: [dSecond, gThird], added: [addedSecond])),
            Theirs(name: "the first line taken out", chart: "[G]Lord God", left: MyChords(marks: [gFirst])),
        ]
    }

    private func moved(_ mark: ChordMark, to line: Int) -> ChordMark {
        var mark = mark
        mark.anchor.line = line
        return mark
    }

    // MARK: What the server says

    private func json(_ chart: String, key: String = "D", version: Int, end: String = #""archived":false"#) -> String {
        songJSON.replacingOccurrences(of: "[D]Holy", with: chart).replacingOccurrences(of: #""key":"D""#, with: #""key":"\#(key)""#)
            .replacingOccurrences(of: #""version":1"#, with: #""version":\#(version)"#).replacingOccurrences(of: #""archived":false"#, with: end)
    }

    private func changes(songs: String = "", prefs: String = "") -> String {
        #"{"notes":[],"serverTime":"2026-10-30T10:56:54Z","prefs":[\#(prefs)],"sundays":[],"readyMarks":[],"songs":[\#(songs)]}"#
    }

    private func settings(_ chords: MyChords) throws -> String {
        func words(_ value: some Encodable) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }
        return """
            {"songID":"\(song)","capo":0,"lyricsOnly":false,"fitOn":true,"columns":"auto","showNotes":true,"updatedAt":"2026-10-30T10:57:00Z",
            "chordMarks":\(try words(chords.marks)),"addedChords":\(try words(chords.added))}
            """
    }

    /// A leader's phone, and the server, with the song and the leader's marks and added chord on it.
    private func leader() async -> (Store, SyncEngine) {
        let (store, _, engine) = await signedIn(changes: changes(songs: json(#"[D]Holy holy\n[G]Lord God"#, version: 1)))
        SyncStub.routes["GET churches/\(church)/songs/\(song)/notes"] = { _ in (200, "[]") }
        SyncStub.routes["PUT churches/\(church)/songs/\(song)/prefs"] = { [song] body in
            let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
            let row = ["songID": song, "lyricsOnly": false].merging(sent) { $1 }
            return (200, String(decoding: try! JSONSerialization.data(withJSONObject: row), as: UTF8.self))
        }
        await engine.syncNow()
        store.setMarks([onD, onG], for: song)
        store.setAddedChords([added], for: song)
        await engine.syncNow()
        XCTAssertEqual(store.outbox, [], "the server holds the marks")
        return (store, engine)
    }

    // MARK: One journey through the sync

    func testUseMineKeepsAMarkOnTheChordTheTeammateChangedAndTellsTheServerAfterTheSong() async throws {
        let (store, engine) = await leader()
        var mine = try XCTUnwrap(store.song(song))
        mine.chordPro += "\n[C]Amen"
        store.saveEdited(mine)
        let theirs = json(teammates[0].chart, version: 2)
        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { _ in (409, #"{"message":"The song changed on the server","server":\#(theirs)}"#) }
        SyncStub.routes["GET churches/\(church)/changes"] = { [text = changes(songs: theirs)] _ in (200, text) }
        await engine.syncNow()
        // The song page is open behind the question.
        store.reconcileMarks(song)
        XCTAssertEqual(store.marks(song), [onG], "the page shows the teammate's chart, where the marked chord is another one")
        XCTAssertEqual(store.prefs(song).markNotice, "Your mark on D was removed: the team changed it to A.")

        store.resolve(try XCTUnwrap(store.conflicts.first), choosing: .mine)
        XCTAssertEqual(store.marks(song), [onD, onG])
        XCTAssertEqual(store.addedChords(song), [added])
        XCTAssertNil(store.prefs(song).markNotice, "the mark is back, so nothing says it was removed")

        SyncStub.routes["PUT churches/\(church)/songs/\(song)"] = { [song] body in (200, storedSong(from: body, id: song, version: 3)) }
        SyncStub.routes["GET churches/\(church)/changes"] = { [text = changes()] _ in (200, text) }
        let sent = await requests { await engine.syncNow() }.filter { $0.hasPrefix("PUT") }
        XCTAssertEqual(sent, ["PUT churches/\(church)/songs/\(song)", "PUT churches/\(church)/songs/\(song)/prefs"])
        let body = try XCTUnwrap(SyncStub.log.last { $0.key == sent.last }?.body)
        let row = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual((row["chordMarks"] as? [[String: Any]])?.map { $0["chord"] as? String }, ["D", "G"])
        XCTAssertEqual(store.marks(song), [onD, onG], "the server's answer changes nothing")
    }

    /// A song of the person's own has no question: the version saved here goes over the one their other device sent, so it keeps its chords the
    /// same way, also when that device deleted the song after changing it.
    func testMyOwnSongSavedHereAfterMyOtherDeviceChangedItKeepsItsMarks() throws {
        let own = Song(id: "typed-own", title: "Own", artist: "Ruth", key: "D", time: "4/4", bpm: 92, chordPro: "[D]Holy holy\n[G]Lord God")
        func fromTheOtherDevice(_ chart: String?, minutes: Double) throws -> OwnSongDTO {
            var song = own
            song.chordPro = chart ?? ""
            let body = chart == nil ? "{}" : String(decoding: try JSONEncoder().encode(song), as: UTF8.self)
            return OwnSongDTO(id: own.id, body: body, updatedAt: Store.now().addingTimeInterval(minutes * 60), deleted: chart == nil)
        }
        for way in ["the song editor", "Edit chart", "Save as a new song"] {
            let store = Store(directory: nil)
            store.startJustMe()
            store.add(own)
            store.setMarks([onD, onG], for: own.id)
            store.setAddedChords([added], for: own.id)
            let opened = try XCTUnwrap(store.song(own.id))
            let opening = store.editorOpening(opened)
            var mine = opened
            mine.chordPro += "\n[C]Amen"
            var session = ChartEditSession(song: opened, marks: [onD, onG], added: [added], scope: .all)
            session.restore(mine)

            store.mergeOwnSongs([try fromTheOtherDevice("[A]Sing praise\n[G]Lord God", minutes: 1)])
            // The song page is open behind the editor.
            store.reconcileMarks(own.id)
            XCTAssertEqual(store.marks(own.id), [onG], way)
            switch way {
            case "the song editor": store.saveFromEditor(mine, openedOn: opening)
            case "Edit chart": _ = store.saveChart(&session)
            default:
                store.mergeOwnSongs([try fromTheOtherDevice(nil, minutes: 2)])
                store.saveAgain(mine, openedOn: opening)
            }
            XCTAssertEqual(store.song(own.id)?.chordPro, mine.chordPro, way)
            XCTAssertEqual(Set(store.marks(own.id)), [onD, onG], way)
            XCTAssertEqual(store.addedChords(own.id), [added], way)
            XCTAssertNil(store.prefs(own.id).markNotice, way)
        }
    }

    /// A chart that no one else changed cost no chords, so a mark the person took off while the editor was open stays off after its Save.
    func testAMarkITookOffWhileTheEditorWasOpenStaysOff() async throws {
        let (store, _) = await leader()
        let opened = try XCTUnwrap(store.song(song))
        let opening = store.editorOpening(opened)
        store.applyChanges(try XCTUnwrap(APIClient.decode(ChangesDTO.self, from: Data(changes(prefs: settings(MyChords(marks: [onG]))).utf8))))
        XCTAssertEqual(store.marks(song), [onG], "my other device took off the mark on D and the added chord")
        var mine = opened
        mine.chordPro += "\n[C]Amen"
        store.saveFromEditor(mine, openedOn: opening)
        XCTAssertEqual(store.song(song)?.chordPro, mine.chordPro)
        XCTAssertEqual(store.marks(song), [onG])
        XCTAssertEqual(store.addedChords(song), [])
    }

    // MARK: Every order

    /// How the person's version and the teammate's came to stand side by side.
    private enum Way: CaseIterable { case refusedSave, editChart, editChartMarking, songEditor }

    /// What can happen between the edit and the answer. The song page matches the marks each time its chart changes.
    private enum Step: String, CaseIterable {
        case pageShown, newerCopy, otherDevice, relaunch, deleted, archived
        var removes: Bool { self == .deleted || self == .archived }
    }

    /// Every order of up to `count` different steps that can happen: a removed song gets no newer copy and no settings, and is removed once.
    private func orders(_ count: Int) -> [[Step]] {
        guard count > 0 else { return [[]] }
        let shorter = orders(count - 1)
        return shorter
            + shorter.filter { $0.count == count - 1 }.flatMap { order in
                Step.allCases.filter { !order.contains($0) && (!order.contains(where: \.removes) || $0 == .pageShown || $0 == .relaunch) }
                    .map { order + [$0] }
            }
    }

    /// The rule: when a person picks Use mine or Bring mine back, the song has the chord marks and added chords it had on their own version,
    /// whatever was shown, pulled or closed between the edit and the answer. Every order of up to 2 steps, before and after the question
    /// comes up, for each way it comes up and each teammate's chart, on the app's own store with the server's words typed here.
    func testInEveryOrderMyVersionHasTheMarksIPutOnIt() async throws {
        var library = await leader().0.state
        // One starter song from the server: a lookup that finds nothing else reads every bundled one, which is most of the time here.
        let starter = library.library.first { $0.starter }!
        library.sync?.starters = [starter]
        // Kept in memory: a store with a file writes the whole of it at every change, and `relaunch` saves and reads the state itself.
        let store = Store(directory: nil)
        var runs = 0
        var faults: [String] = []
        for theirs in teammates {
            let words = try Words(self, theirs)
            for order in orders(2) {
                for way in Way.allCases {
                    // A refused save asks at once; an editor asks at its Save, and closes with the app.
                    let asks = way == .refusedSave ? [0] : (0...order.count).filter { !order.prefix($0).contains(.relaunch) }
                    for ask in asks {
                        runs += 1
                        store.mutate { $0 = library }
                        if let fault = run(store, way, words, Array(order.prefix(ask)), Array(order.dropFirst(ask))) {
                            let steps = order.map(\.rawValue)
                            faults.append("\(theirs.name), \(way), \(steps.prefix(ask)), Save, \(steps.dropFirst(ask)): \(fault)")
                        }
                    }
                }
            }
        }
        XCTAssertEqual(faults.prefix(5), [], "\(faults.count) of \(runs) orders")
        XCTAssertEqual(runs, 952)
    }

    /// The server's answers for one teammate's chart.
    private struct Words {
        let theirs: Theirs
        let copy: SongDTO
        let pulled, newer, deleted, archived, settings, settingsOfNewer: ChangesDTO

        @MainActor init(_ test: UseMineMarksTests, _ theirs: Theirs) throws {
            func read<T: Decodable>(_ type: T.Type, _ text: String) throws -> T { try XCTUnwrap(APIClient.decode(type, from: Data(text.utf8))) }
            func song(_ version: Int, _ end: String) -> String { test.json(theirs.chart, key: theirs.key, version: version, end: end) }
            self.theirs = theirs
            copy = try read(SongDTO.self, song(2, #""archived":false"#))
            pulled = try read(ChangesDTO.self, test.changes(songs: song(2, #""archived":false"#)))
            newer = try read(ChangesDTO.self, test.changes(songs: test.json("[F]Other words", version: 3)))
            deleted = try read(ChangesDTO.self, test.changes(songs: song(4, #""archived":false,"deletedAt":"2026-10-30T10:57:00Z""#)))
            archived = try read(ChangesDTO.self, test.changes(songs: song(4, #""archived":true"#)))
            settings = try read(ChangesDTO.self, test.changes(prefs: test.settings(theirs.left)))
            settingsOfNewer = try read(ChangesDTO.self, test.changes(prefs: test.settings(MyChords())))
        }
    }

    /// One order, from the edit to the answer: nil, or what is wrong after it.
    private func run(_ store: Store, _ way: Way, _ words: Words, _ before: [Step], _ after: [Step]) -> String? {
        let opened = store.song(song)!
        var mine = opened
        mine.chordPro += "\n[C]Amen"
        let opening = store.editorOpening(opened)
        var session = ChartEditSession(song: opened, marks: store.marks(song), added: store.addedChords(song), scope: .all, base: opening.version)
        session.restore(mine)
        var expected = MyChords(marks: [onD, onG], added: [added])
        if way == .editChartMarking {
            session.setSide(.me)
            session.setMark(onC.kind, on: ChartChordTarget(anchor: onC.anchor, chord: onC.chord, mark: nil, offset: 0))
            expected.marks.append(onC)
        }
        var (left, server) = (words.theirs.left, MyChords(marks: [onD, onG], added: [added]))

        /// A round sends what waits before it pulls. The engine's own part of it is in the journey above.
        func round(_ changes: ChangesDTO) {
            if store.outbox.contains(.prefs(song)) {
                server = store.prefs(song).chords
                store.cancel(.prefs(song))
                store.prefsSettled(song, store.prefs(song))
            }
            store.applyChanges(changes)
        }
        func take(_ step: Step) {
            switch step {
            case .pageShown: store.reconcileMarks(song)
            case .newerCopy:
                round(words.newer)
                left = MyChords()
            case .otherDevice:
                let newer = left == MyChords()
                round(newer ? words.settingsOfNewer : words.settings)
                server = left
            case .relaunch:
                let saved = try! JSONEncoder().encode(store.state)
                store.mutate { $0 = try! JSONDecoder().decode(SavedState.self, from: saved) }
            case .deleted: round(words.deleted)
            case .archived: round(words.archived)
            }
        }

        var id = song
        if way == .refusedSave {
            store.saveEdited(mine)
            store.recordConflict(mine: mine, theirs: words.copy)
        } else {
            round(words.pulled)
            before.forEach(take)
            if way != .songEditor {
                guard store.saveChart(&session) == .asked else { return "Edit chart asked nothing" }
            } else if store.song(song) != nil {
                store.saveFromEditor(mine, openedOn: opening)
            } else {
                // The editor asks to save as a new song, and then nothing is left to answer.
                id = "typed-again"
                mine.id = id
                store.saveAgain(mine, openedOn: opening)
            }
        }
        after.forEach(take)
        if id == song {
            guard let question = store.conflicts.first else { return "no question is up" }
            let songs = Set(store.state.customSongs.map(\.id))
            store.resolve(question, choosing: .mine)
            if let new = store.state.customSongs.first(where: { !songs.contains($0.id) }) { id = new.id }
        }
        // The page shows the chart that was picked.
        store.reconcileMarks(id)
        let (marks, chords) = (store.marks(id), store.addedChords(id))
        guard marks.count == expected.marks.count, Set(marks) == Set(expected.marks), chords == expected.added else {
            return "marks \(marks.map { "\($0.chord) on line \($0.anchor.line)" }), added \(chords.map(\.chord))"
        }
        if store.song(id)?.chordPro != mine.chordPro { return "the chart is not mine" }
        if let notice = store.prefs(id).markNotice { return "it says: \(notice)" }
        guard id == song else { return nil }
        let waiting = store.outbox.waiting
        guard let theSong = waiting.firstIndex(of: .song(id)) else { return "the song is not sent" }
        guard let theChords = waiting.firstIndex(of: .prefs(id)) else {
            return Set(server.marks) == Set(expected.marks) && server.added == expected.added ? nil : "the server is not told"
        }
        return theSong < theChords ? nil : "the chords go before the song"
    }
}
