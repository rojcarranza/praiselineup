// chord marks and editing the chart by tapping (`ChordEditTests`: a chord removed, added, moved or changed, or a word
// edited, by tapping saves the ChordPro typing it would, with the rest of the file as it was; Undo, Redo and Revert;
// a saved version back in the editor until Save; a person's hide, strike and swap marks on their own chart alone,
// kept across a relaunch and never in the ChordPro, following a key change and a capo; a mark finding its chord again
// after the team's change, or going with one notice; drawings and marks following their words when a chord is added
// or removed in their line; the marks travelling with the song's personal settings in the server's shape; the chord
// picker's suggestions and typed chords)

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-112, the captain's ask): "easily modify the song and chords, like adjust in an interactive way that I can remove the chords,
/// strike through it, change the chords instead of editing the text ... like a word document ... save it or revert it", and "there's a chords
/// that I don't need it but for keyboard, they need it". Done when a change made by tapping saves the same ChordPro typing it would; a person's
/// marks hide, strike or swap a chord on their own chart alone and follow a key change and a capo; a mark finds its chord again after the team's
/// change or goes with one notice; drawings follow their words through an edit; the editor undoes, redoes and reverts; and the marks travel with
/// the song's personal settings, which the server keeps per person.
@MainActor
final class ChordEditTests: XCTestCase {
    private func makeStore() -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-edit-\(UUID().uuidString)")
        return (Store(directory: dir), dir)
    }

    private var grace: Song { Store(directory: nil).song("grace")! }

    private func anchor(_ s: Int, _ l: Int, _ seg: Int) -> InkAnchor { InkAnchor(section: s, line: l, segment: seg) }

    /// A church song in D with the slash chord of the captain's example.
    private var hymn: Song {
        Song(
            id: "hymn", title: "Evening Hymn", artist: "Traditional", key: "D", time: "3/4", bpm: 72,
            chordPro: """
                {start_of_verse: Verse 1}
                [D]Abide with [D/F#]me, fast [G]falls the [A]tide
                [D]The darkness [Bm]deepens, [A]Lord a[D]bide
                {end_of_verse}
                """)
    }

    // MARK: For everyone: tapping saves what typing would

    func testTapEditsSaveTheSameChordProAsTyping() {
        let song = grace
        var session = ChartEditSession(song: song, marks: [], scope: .all)
        let first = "A[G]mazing [G7]grace, how [C]sweet the [G]sound"
        // Changing the chords' number or order takes the line's beats with them (change 19), so each typed edit drops that line too.
        func typed(_ line: String) -> String { song.chordPro.replacingOccurrences(of: first + "\n{x_beats: 3 3 3 3}", with: line) }

        // Remove chord: the G7 over "grace," goes and its words join the G before them.
        session.removeChord(ChartChordTarget(anchor: anchor(0, 0, 2), chord: "G7", mark: nil, offset: 8))
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, how [C]sweet the [G]sound"))
        // Add a chord here: D over "how".
        session.addChord("D", at: ChartWordTarget(anchor: anchor(0, 0, 1), offset: 15, text: "how "))
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how [C]sweet the [G]sound"))
        // Move to another word: the C from "sweet" to "the".
        session.moveChord(
            ChartChordTarget(anchor: anchor(0, 0, 3), chord: "C", mark: nil, offset: 19), to: ChartWordTarget(anchor: anchor(0, 0, 3), offset: 25, text: "the ")
        )
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how sweet [C]the [G]sound"))
        XCTAssertNil(session.moving)
        // Edit the word: the chords after it keep their words.
        session.editWord(ChartWordTarget(anchor: anchor(0, 0, 2), offset: 19, text: "sweet "), to: "sweetly")
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how sweetly [C]the [G]sound"))
        // Change chord: the G at the end becomes G/B.
        session.changeChord(ChartChordTarget(anchor: anchor(0, 0, 4), chord: "G", mark: nil, offset: 31), to: "G/B")
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how sweetly [C]the [G/B]sound"))
        XCTAssertEqual(session.changeCount, 5)
        XCTAssertEqual(ChordPro.parse(session.song.chordPro).sections.count, 4, "the other sections, comments and the repeat are as they were")

        // Undo steps back through the changes; Redo forward; Revert is one step back to the save, which Undo takes back too.
        session.undo()
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how sweetly [C]the [G]sound"))
        session.redo()
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how sweetly [C]the [G/B]sound"))
        for _ in 0..<5 { session.undo() }
        XCTAssertEqual(session.song.chordPro, song.chordPro)
        XCTAssertFalse(session.canUndo)
        XCTAssertTrue(session.canRedo)
        XCTAssertFalse(session.hasChanges)
        session.redo()
        session.redo()
        XCTAssertTrue(session.hasChanges)
        session.revert()
        XCTAssertFalse(session.hasChanges)
        XCTAssertEqual(session.song.chordPro, song.chordPro)
        session.undo()
        XCTAssertEqual(session.song.chordPro, typed("A[G]mazing grace, [D]how [C]sweet the [G]sound"), "Undo takes Revert back")
        session.markSaved()
        XCTAssertFalse(session.hasChanges)
        XCTAssertFalse(session.canUndo)
        XCTAssertFalse(session.canRedo)
    }

    func testOneChartLineChangesAndTheRestOfTheFileStaysAsTyped() {
        let text = """
            {title: Holy}
            {key: D}

            {start_of_verse: Verse 1}
              [D]Holy, holy, [Bm]holy!
            {comment: keys only}
            Early in the [A]morning
            {end_of_verse}

            {chorus: Verse 1}
            """
        let line = ChartLineModel("[D]Early in the [A]morning")
        let edited = ChordPro.replacingLine(in: text, section: 0, line: 1, with: line)
        XCTAssertEqual(edited, text.replacingOccurrences(of: "Early in the [A]morning", with: "[D]Early in the [A]morning"))
        let indented = ChordPro.replacingLine(in: text, section: 0, line: 0, with: ChartLineModel("[D]Holy, holy, [G]holy!"))
        XCTAssertEqual(indented, text.replacingOccurrences(of: "  [D]Holy, holy, [Bm]holy!", with: "  [D]Holy, holy, [G]holy!"), "the line keeps its indent")
        XCTAssertEqual(ChordPro.replacingLine(in: text, section: 1, line: 0, with: line), text, "a repeat has no line of its own")
        XCTAssertEqual(ChordPro.parse(edited).sections[0].lines[1], line)
    }

    func testASavedVersionComesBackIntoTheEditorUntilSave() {
        let (store, _) = makeStore()
        let first = hymn
        store.saveEdited(first, at: Date(timeIntervalSince1970: 1_000))
        var later = first
        later.chordPro = first.chordPro.replacingOccurrences(of: "[D/F#]me", with: "[D]me")
        store.saveEdited(later, at: Date(timeIntervalSince1970: 2_000))
        let versions = store.revisions(of: "hymn")
        XCTAssertEqual(versions.map(\.song.chordPro), [later.chordPro, first.chordPro], "newest first")

        var session = ChartEditSession(song: later, marks: [], scope: .all)
        session.restore(versions[1].song)
        XCTAssertTrue(session.hasChanges)
        XCTAssertEqual(session.song.chordPro, first.chordPro)
        XCTAssertEqual(session.song.id, "hymn")
        XCTAssertEqual(store.song("hymn")?.chordPro, later.chordPro, "nothing changes for the team until Save")
    }

    /// Intent (the gate's review of PLS-112's chord editor): a version's number does not shift when older versions drop off the device.
    func testVersionNumberDoesNotShiftWhenOlderVersionsDropOff() {
        let (store, _) = makeStore()
        var song = hymn
        var numbers: [Int] = []
        for i in 1...12 {
            let number = store.saveEdited(song, at: Date(timeIntervalSince1970: Double(i * 1_000)))
            numbers.append(number)
            song.chordPro = song.chordPro.replacingOccurrences(of: "[D]", with: "[D#]")
        }

        XCTAssertEqual(numbers, Array(1...12), "returned numbers should be 1 through 12")
        let versions = store.revisions(of: "hymn")
        XCTAssertEqual(versions.count, 10, "only the last ten versions are kept")
        XCTAssertEqual(versions.map(\.number), [12, 11, 10, 9, 8, 7, 6, 5, 4, 3], "newest first, with the correct numbers")
        XCTAssertEqual(versions[0].number, 12, "newest revision's number is 12")
        XCTAssertEqual(versions[9].number, 3, "oldest kept version's number is 3")
    }

    // MARK: Just for me: marks on my chart alone

    func testMarksHideStrikeOrSwapAChordOnMyChartAlone() {
        let song = grace
        let g7 = ChordMark(anchor: anchor(0, 0, 2), chord: "G7", word: "grace, how", kind: .hide)
        let d = ChordMark(anchor: anchor(0, 1, 3), chord: "D", word: "me!", kind: .strike)
        let c = ChordMark(anchor: anchor(0, 0, 3), chord: "C", word: "sweet the", kind: .play("Cadd9"))
        let stale = ChordMark(anchor: anchor(0, 0, 1), chord: "Em", word: "mazing", kind: .hide)
        let read = ChordMarks.apply([g7, d, c, stale], to: song.chart.sections, editing: false)
        XCTAssertNil(read[0].lines[0].segments[2].chord, "a hidden chord is gone")
        XCTAssertEqual(read[0].lines[0].segments[2].text, "grace, how ", "and its words stay")
        XCTAssertEqual(read[0].lines[1].segments[3].mark, .strike)
        XCTAssertEqual(read[0].lines[1].segments[3].chord, "D")
        XCTAssertEqual(read[0].lines[0].segments[3].chord, "Cadd9")
        XCTAssertEqual(read[0].lines[0].segments[3].mark, .play("C"))
        XCTAssertEqual(read[0].lines[0].segments[1].chord, "G")
        XCTAssertNil(read[0].lines[0].segments[1].mark, "a mark whose chord is not there is left out")
        let editing = ChordMarks.apply([g7], to: song.chart.sections, editing: true)
        XCTAssertEqual(editing[0].lines[0].segments[2].chord, "G7", "editing, a hidden chord stands as a ghost")
        XCTAssertEqual(editing[0].lines[0].segments[2].mark, .hide)

        // The session records the team's chord and the word; Back to the team's chord takes the mark away.
        var session = ChartEditSession(song: song, marks: [], scope: .me)
        session.setMark(.strike, on: ChartChordTarget(anchor: anchor(0, 1, 3), chord: "D", mark: nil, offset: 24))
        XCTAssertEqual(session.marks, [d])
        session.setMark(.play("Cadd9"), on: ChartChordTarget(anchor: anchor(0, 0, 3), chord: "C", mark: nil, offset: 19))
        XCTAssertEqual(session.marks, [d, c])
        session.setMark(.hide, on: ChartChordTarget(anchor: anchor(0, 0, 3), chord: "Cadd9", mark: .play("C"), offset: 19))
        XCTAssertEqual(
            session.marks.last, ChordMark(anchor: anchor(0, 0, 3), chord: "C", word: "sweet the", kind: .hide), "one mark per chord, on the team's chord")
        session.setMark(nil, on: ChartChordTarget(anchor: anchor(0, 1, 3), chord: "D", mark: .strike, offset: 24))
        XCTAssertEqual(session.marks.count, 1)
        XCTAssertEqual(session.song.chordPro, song.chordPro, "marks never change the team's text")

        // Saved with this person's song settings, on this device; the team's chart and another device's chart are as they were.
        let (store, dir) = makeStore()
        store.setMarks([d, c], for: "grace")
        XCTAssertEqual(Store(directory: dir).marks("grace"), [d, c])
        XCTAssertEqual(store.song("grace")?.chordPro, song.chordPro)
        XCTAssertTrue(makeStore().0.marks("grace").isEmpty)
        store.setMarks([], for: "grace")
        XCTAssertNil(Store(directory: dir).prefs("grace").marks)
    }

    func testMarksFollowAKeyChangeAndACapo() {
        let struck = ChordMark(anchor: anchor(0, 0, 1), chord: "D/F#", word: "me, fast", kind: .strike)
        let swapped = ChordMark(anchor: anchor(0, 0, 2), chord: "G", word: "falls the", kind: .play("D"))
        // The person plays in E: the chart is spelled in E and the struck D/F# is a struck E/G#.
        let shownInE = ChordDisplay(writtenKey: "D", key: "E")
        let sections = ChordMarks.apply([struck], to: hymn.chart.sections, editing: false)
        XCTAssertEqual(sections[0].lines[0].segments[1].mark, .strike)
        XCTAssertEqual(shownInE.name(for: sections[0].lines[0].segments[1].chord!), "E/G♯")
        // With a capo on 2 in E the chart shows D shapes, and the mark is still on that chord.
        XCTAssertEqual(ChordDisplay(writtenKey: "D", key: "E", capo: 2).name(for: sections[0].lines[0].segments[1].chord!), "D/F♯")
        // A Sunday's lineup writes the song in E: the marks move with it, the swapped chord too.
        XCTAssertEqual(ChordMarks.transposed([struck, swapped], from: "D", to: "E").map(\.chord), ["E/G#", "A"])
        XCTAssertEqual(ChordMarks.transposed([swapped], from: "D", to: "E").first?.kind, .play("E"))
        let (store, _) = makeStore()
        store.add(hymn)
        store.setMarks([struck, swapped], for: "hymn")
        var lineup = store.lineup(for: store.nextDate.id)
        lineup.entries.append(LineupEntry(songID: "hymn", key: "E"))
        store.saveLineup(lineup, for: store.nextDate.id)
        let sunday = store.lineupSong("hymn")!
        XCTAssertEqual(sunday.key, "E")
        let shown = ChordMarks.apply(store.shownMarks(for: sunday), to: sunday.chart.sections, editing: false)
        XCTAssertEqual(shown[0].lines[0].segments[1].mark, .strike)
        XCTAssertEqual(shown[0].lines[0].segments[1].chord, "E/G#")
        XCTAssertEqual(shown[0].lines[0].segments[2].chord, "E")
        XCTAssertEqual(shown[0].lines[0].segments[2].mark, .play("A"))
    }

    // MARK: The team changes the chart

    func testAMarkFindsItsChordAgainOrGoesWithOneNotice() {
        let struck = ChordMark(anchor: anchor(0, 0, 1), chord: "D/F#", word: "me, fast", kind: .strike)
        let hidden = ChordMark(anchor: anchor(0, 0, 2), chord: "G", word: "falls the", kind: .hide)
        func sections(_ line: String) -> [ChartSectionModel] { ChordPro.parse("{start_of_verse: Verse 1}\n\(line)\n{end_of_verse}").sections }

        // Nothing changed, or only words elsewhere: the marks stay where they are.
        var result = ChordMarks.reconcile([struck, hidden], with: sections("[D]Abide with [D/F#]me, fast [G]falls the [A]tide"))
        XCTAssertEqual(result.kept, [struck, hidden])
        XCTAssertTrue(result.dropped.isEmpty)
        // A chord added before them: the same chords over the same words, further along the line, take their marks along.
        result = ChordMarks.reconcile([struck, hidden], with: sections("[D]Abide [A]with [D/F#]me, fast [G]falls the [A]tide"))
        XCTAssertEqual(result.kept.map(\.anchor.segment), [2, 3])
        XCTAssertTrue(result.dropped.isEmpty)
        // The marked chord changed: the mark goes, and the notice names what stands there now, spelled as the person's chart does.
        result = ChordMarks.reconcile([struck, hidden], with: sections("[D]Abide with [D]me, fast [G]falls the [A]tide"))
        XCTAssertEqual(result.kept, [hidden])
        XCTAssertEqual(
            ChordMarks.notice(for: result.dropped, name: ChordDisplay.identity.name(for:)), "Your mark on D/F♯ was removed: the team changed it to D.")
        // Taken out altogether.
        result = ChordMarks.reconcile([struck], with: sections("[D]Abide with me, fast [G]falls the [A]tide"))
        XCTAssertEqual(ChordMarks.notice(for: result.dropped), "Your mark on D/F# was removed: the team took that chord out.")
        // Two at once.
        result = ChordMarks.reconcile([struck, hidden], with: sections("[D]Abide with [D]me, fast [Em]falls the [A]tide"))
        XCTAssertEqual(ChordMarks.notice(for: result.dropped), "Your marks on D/F# and G were removed: the team changed those chords.")
        XCTAssertNil(ChordMarks.notice(for: []))

        // On the device: the team's save reaches the store, the marks are settled and the notice waits to be read once.
        let (store, dir) = makeStore()
        store.add(hymn)
        store.setMarks([struck, hidden], for: "hymn")
        var changed = hymn
        changed.chordPro = hymn.chordPro.replacingOccurrences(of: "[D/F#]me", with: "[D]me")
        store.saveEdited(changed)
        store.reconcileMarks("hymn", name: ChordDisplay.identity.name(for:))
        XCTAssertEqual(store.marks("hymn"), [hidden])
        XCTAssertEqual(store.prefs("hymn").markNotice, "Your mark on D/F♯ was removed: the team changed it to D.")
        XCTAssertEqual(Store(directory: dir).prefs("hymn").markNotice, store.prefs("hymn").markNotice, "kept until read")
        store.clearMarkNotice("hymn")
        XCTAssertNil(store.prefs("hymn").markNotice)
        store.reconcileMarks("hymn")
        XCTAssertNil(store.prefs("hymn").markNotice, "nothing to say when every mark is in place")
        XCTAssertEqual(store.marks("hymn"), [hidden])
    }

    /// Intent (issue #1739 named the band on its songs): the notice about a mark a band's change took away says band.
    func testTheNoticeOnABandsSongNamesTheBand() throws {
        let (store, _) = makeStore()
        store.startSampleBand()
        store.add(hymn)
        let mark = ChordMark(anchor: anchor(0, 0, 1), chord: "D/F#", word: "me, fast", kind: .strike)
        store.setMarks([mark], for: "hymn")
        var changed = hymn
        changed.chordPro = hymn.chordPro.replacingOccurrences(of: "[D/F#]me", with: "[D]me")
        store.saveEdited(changed)
        store.reconcileMarks("hymn", name: ChordDisplay.identity.name(for:))
        XCTAssertEqual(store.prefs("hymn").markNotice, "Your mark on D/F♯ was removed: the band changed it to D.")
    }

    func testDrawingsAndMarksFollowTheirWordsWhenAChordIsAddedOrRemovedInTheirLine() {
        let old = ChartLineModel("[D]Abide with [G]me")
        let added = old.settingChord(at: 6, to: "A")
        XCTAssertEqual(added.chordPro, "[D]Abide [A]with [G]me")
        XCTAssertEqual(added.segmentMap(from: old), [0: 0, 1: 2])
        let removed = old.settingChord(at: 11, to: nil)
        XCTAssertEqual(removed.chordPro, "[D]Abide with me")
        XCTAssertEqual(removed.segmentMap(from: old), [0: 0, 1: 0])

        // Ink with no word is addressed by its segment; it follows the segment's words, and ink on another line stays.
        let (store, _) = makeStore()
        store.add(hymn)
        let drawn = [anchor(0, 0, 0), anchor(0, 0, 1), anchor(0, 0, 2), anchor(0, 0, 3), anchor(0, 1, 1)]
        store.setInk(drawn.map { InkGroup(anchor: $0, drawing: Data([1])) }, for: "hymn", key: "D", capo: 0, lyricsOnly: false)

        // The session's marks follow at once, the ink when the chart is saved.
        let struck = ChordMark(anchor: anchor(0, 0, 1), chord: "D/F#", word: "me, fast", kind: .strike)
        var session = ChartEditSession(song: hymn, marks: [struck], scope: .all)
        session.addChord("A", at: ChartWordTarget(anchor: anchor(0, 0, 0), offset: 6, text: "with "))
        XCTAssertEqual(session.marks.map(\.anchor), [anchor(0, 0, 2)])
        _ = store.saveChart(&session)
        XCTAssertEqual(
            store.ink("hymn", key: "D", capo: 0, lyricsOnly: false)?.groups.map(\.anchor),
            [anchor(0, 0, 0), anchor(0, 0, 2), anchor(0, 0, 3), anchor(0, 0, 4), anchor(0, 1, 1)])
        // A leader who changes the marked chord itself loses the mark at once, with no notice: the change was theirs.
        session.changeChord(ChartChordTarget(anchor: anchor(0, 0, 2), chord: "D/F#", mark: .strike, offset: 11), to: "D")
        XCTAssertTrue(session.marks.isEmpty)
        XCTAssertTrue(session.marksChanged)
    }

    /// A drawing on a bar names it by the bar's number, which a restored version with other chords in the row must not read as a word's.
    func testADrawingOnABarKeepsItsBarThroughARestoredVersion() throws {
        var song = hymn
        song.chordPro = "{start_of_verse: Verse 1}\n[D] / / / | [G] / / / |\n{end_of_verse}"
        var version = song
        version.chordPro = "{start_of_verse: Verse 1}\n[A] / / / | [D] / / / | [G] / / / |\n{end_of_verse}"
        let (store, _) = makeStore()
        store.add(song)
        let drawn = (0...1).map { InkGroup(anchor: anchor(0, 0, 0), drawing: Data([1]), word: InkWord(index: $0, x: 1, y: 1, letters: 2)) }
        store.setInk(drawn, for: song.id, key: "D", capo: 0, lyricsOnly: false)
        var session = ChartEditSession(song: try XCTUnwrap(store.song(song.id)), marks: [], scope: .all)
        session.restore(version)
        XCTAssertEqual(session.song.chordPro, version.chordPro)
        _ = store.saveChart(&session)
        let now = try XCTUnwrap(store.ink(song.id, key: "D", capo: 0, lyricsOnly: false)).groups
        XCTAssertEqual(now.map(\.anchor), [anchor(0, 0, 0), anchor(0, 0, 0)], "a row of bars is one piece")
        XCTAssertEqual(now.map(\.word?.index), [1, 2], "D and G are the second and third bar now")
    }

    /// A drawing kept by a word names it by its number in its chord's segment, which changes when a chord is taken away, added or
    /// moved: a line under "falls" went to "me" with only its segment followed.
    func testADrawingByAWordStaysWithItThroughTheSavedChartEdit() throws {
        let (store, _) = makeStore()
        store.add(hymn)
        func drawn(_ segment: Int, _ word: Int) -> InkGroup {
            InkGroup(anchor: anchor(0, 0, segment), drawing: Data([1]), word: InkWord(index: word, x: 0, y: 0, letters: 1))
        }
        func words() throws -> [String] {
            let line = try XCTUnwrap(store.song("hymn")).chart.sections[0].lines[0]
            return try XCTUnwrap(store.ink("hymn", key: "D", capo: 0, lyricsOnly: false)).groups.map { group in
                line.pieces(showingChords: true).first { $0.segment == group.anchor.segment && $0.word == group.word?.index }?.text ?? "gone"
            }
        }
        // "with" under D, "me," under D/F# and "falls" under G.
        store.setInk([drawn(0, 1), drawn(1, 0), drawn(2, 0)], for: "hymn", key: "D", capo: 0, lyricsOnly: false)
        XCTAssertEqual(try words(), ["with ", "me, ", "falls "])

        var session = ChartEditSession(song: try XCTUnwrap(store.song("hymn")), marks: [], scope: .all)
        session.removeChord(ChartChordTarget(anchor: anchor(0, 0, 2), chord: "G", offset: 20))
        _ = store.saveChart(&session)
        XCTAssertEqual(try words(), ["with ", "me, ", "falls "], "G taken away")

        session.addChord("Bm", at: ChartWordTarget(anchor: anchor(0, 0, 0), offset: 6, text: "with "))
        _ = store.saveChart(&session)
        XCTAssertEqual(try words(), ["with ", "me, ", "falls "], "Bm added over with")

        // A longer first word moves every later segment's start.
        session.editWord(ChartWordTarget(anchor: anchor(0, 0, 0), offset: 0, text: "Abide "), to: "Remaining")
        _ = store.saveChart(&session)
        XCTAssertEqual(try words(), ["with ", "me, ", "falls "], "a word before them made longer")
    }

    /// Intent (the gate's review of PLS-112's chord editor): editing one of two chords written at one place ("[G][C]word"), which the
    /// parser allows, keeps the other where it is.
    func testEditingOneOfTwoChordsAtOnePlaceKeepsTheOther() {
        let line = ChartLineModel("[G][C]Lord of all")
        XCTAssertEqual(line.settingChord(at: 0, segment: 0, to: nil).chordPro, "[C]Lord of all")
        XCTAssertEqual(line.settingChord(at: 0, segment: 1, to: "D").chordPro, "[G][D]Lord of all")
        XCTAssertEqual(line.settingChord(at: 0, to: "D").chordPro, "[D][C]Lord of all")
        XCTAssertEqual(line.movingChord(from: 0, segment: 1, to: 5).chordPro, "[G]Lord [C]of all")
        XCTAssertEqual(line.settingChord(at: 0, segment: 7, to: nil), line)

        let song = Song(
            id: "test", title: "Test", artist: "Test", key: "D", time: "3/4", bpm: 72,
            chordPro: """
                {start_of_verse: Verse 1}
                [G][C]Lord of all
                {end_of_verse}
                """)
        var session = ChartEditSession(song: song, marks: [], scope: .all)
        // Move to another word, then a tap on the word the chord is over, or on a chord there: nothing changes and the move ends.
        let (g, c) = (ChartChordTarget(anchor: anchor(0, 0, 0), chord: "G", offset: 0), ChartChordTarget(anchor: anchor(0, 0, 1), chord: "C", offset: 0))
        for chord in [g, c] {
            for tap in [.tapWord(ChartWordTarget(anchor: anchor(0, 0, 1), offset: 0, text: "Lord ")), .tapChord(g), .tapChord(c)] as [ChartEditSession.Send] {
                session.send(.startMove(chord))
                session.send(tap)
                XCTAssertEqual(session.song.chordPro, song.chordPro, "\(chord.chord) moved by \(tap)")
                XCTAssertFalse(session.hasChanges)
                XCTAssertNil(session.moving)
            }
        }
        session.removeChord(g)
        XCTAssertEqual(session.song.chart.sections[0].lines[0].chordPro, "[C]Lord of all")
    }

    /// Intent (the gate's review of PLS-112's chord editor): a tap edit in a song whose text has Windows line endings changes its one
    /// line and leaves every line ending as it was, so no blank line is doubled.
    func testATapEditKeepsWindowsLineEndings() {
        let text =
            "{start_of_verse: Verse 1}\r\n[D]Abide with [D/F#]me, fast [G]falls the [A]tide\r\n[D]The darkness [Bm]deepens, [A]Lord a[D]bide\r\n{end_of_verse}\r\n"
        let edited = ChordPro.replacingLine(in: text, section: 0, line: 0, with: ChartLineModel("[D]Abide with [D]me, fast [G]falls the [A]tide"))
        XCTAssertEqual(edited, text.replacingOccurrences(of: "[D/F#]me", with: "[D]me"), "every \\r\\n is still there and nothing else moved")
        XCTAssertFalse(edited.contains("\n\n"), "no blank line is doubled")
        let plain = text.replacingOccurrences(of: "\r\n", with: "\n")
        let plainEdited = ChordPro.replacingLine(in: plain, section: 0, line: 0, with: ChartLineModel("[D]Abide with [D]me, fast [G]falls the [A]tide"))
        XCTAssertEqual(plainEdited, plain.replacingOccurrences(of: "[D/F#]me", with: "[D]me"), "plain files are unchanged by the fix")
    }

    /// Intent (the gate's review of PLS-112's chord editor): a word a leader types cannot turn into a chord or a directive.
    func testATypedWordCannotBecomeAChordOrADirective() {
        let song = grace
        var session = ChartEditSession(song: song, marks: [], scope: .all)

        // typedWord helper cleans the string: removes brackets, braces, and newlines, keeps inner whitespace.
        XCTAssertEqual(ChartEditSession.typedWord(" [x]{y}\nz "), "xyz")
        XCTAssertEqual(ChartEditSession.typedWord("[]"), "")
        XCTAssertEqual(ChartEditSession.typedWord("{[sweet]}"), "sweet")
        XCTAssertEqual(ChartEditSession.typedWord("#x"), "x")
        XCTAssertEqual(ChartEditSession.typedWord("no#1"), "no#1")

        // When editWord is called with a word containing brackets, the cleaned version is used and nothing is injected.
        // A word that becomes empty after cleaning leaves the line unchanged.
        let before = session.song.chordPro
        // Get the first word target from the first line for testing.
        let firstLine = session.song.chart.sections[0].lines[0]
        let firstSegmentText = firstLine.segments[0].text
        let wordTarget = ChartWordTarget(anchor: anchor(0, 0, 0), offset: 0, text: firstSegmentText)

        session.editWord(wordTarget, to: "[]")
        XCTAssertEqual(session.song.chordPro, before, "editing with only brackets leaves the line unchanged")

        session.editWord(wordTarget, to: "{[test]}")
        XCTAssertNotEqual(session.song.chordPro, before, "editing with a non-empty cleaned value changes the line")
        XCTAssertFalse(session.song.chordPro.contains("{[test]}"), "the injected chord notation is not in the result")
        XCTAssertTrue(session.song.chordPro.contains("test"), "the cleaned word is present")

        // Editing the first word of a line that has no chord before it to "#A" leaves the song unchanged and ChordPro still parses it.
        let amazingSong = Song(
            id: "test", title: "Test", artist: "Test", key: "D", time: "3/4", bpm: 72,
            chordPro: """
                {start_of_verse: Verse 1}
                A[G]mazing grace, [D]how sweet [C]the [G]sound
                {end_of_verse}
                """)
        var amazingSession = ChartEditSession(song: amazingSong, marks: [], scope: .all)
        let amazingBefore = amazingSession.song.chordPro
        amazingSession.editWord(ChartWordTarget(anchor: anchor(0, 0, 0), offset: 0, text: "A"), to: "#A")
        XCTAssertEqual(amazingSession.song.chordPro, amazingBefore, "editing first word with # leaves the line unchanged")
        XCTAssertFalse(amazingSession.song.chordPro.contains("#A"), "no comment marker in the result")
        XCTAssertEqual(
            ChordPro.parse(amazingSession.song.chordPro).sections.count, ChordPro.parse(amazingBefore).sections.count,
            "the file still parses with the same sections")
    }

    // MARK: Piece 2: marks travel with the song's personal settings

    func testMarksTravelWithTheSongsPersonalSettings() throws {
        let mark = ChordMark(anchor: anchor(1, 2, 3), chord: "D/F#", word: "me, fast", kind: .play("D"))
        let (store, _) = makeStore()
        XCTAssertNil(store.state.prefBody(SongPrefs()).chordMarks, "marks not changed here are left out, which keeps the server's")
        store.setMarks([mark], for: "holy")
        XCTAssertEqual(store.state.prefBody(store.prefs("holy")).chordMarks, [mark])
        store.setMarks([], for: "holy")
        XCTAssertEqual(store.state.prefBody(store.prefs("holy")).chordMarks, [], "marks taken off here are sent as none, which clears the server's")

        // The wire form the server keeps: one address, the chord, its word, the action and the swap.
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(mark)) as? [String: Any]
        XCTAssertEqual(json?["sectionIndex"] as? Int, 1)
        XCTAssertEqual(json?["lineIndex"] as? Int, 2)
        XCTAssertEqual(json?["segmentIndex"] as? Int, 3)
        XCTAssertEqual(json?["chord"] as? String, "D/F#")
        XCTAssertEqual(json?["word"] as? String, "me, fast")
        XCTAssertEqual(json?["action"] as? String, "swap")
        XCTAssertEqual(json?["swapTo"] as? String, "D")
        XCTAssertEqual(try JSONDecoder().decode(ChordMark.self, from: JSONEncoder().encode(mark)), mark)
        let hidden = try JSONDecoder().decode(
            ChordMark.self, from: Data(#"{"sectionIndex":0,"lineIndex":0,"segmentIndex":1,"chord":"G","word":"falls","action":"hide"}"#.utf8))
        XCTAssertEqual(hidden.kind, .hide)
        XCTAssertThrowsError(
            try JSONDecoder().decode(
                ChordMark.self, from: Data(#"{"sectionIndex":0,"lineIndex":0,"segmentIndex":1,"chord":"G","word":"falls","action":"tag"}"#.utf8)))

        // Another device's answer sets the marks; a server that does not send them leaves the device's alone; an empty list clears them.
        let id = UUID()
        var state = store.state
        func dto(_ marks: [ChordMark]?) -> PrefDTO {
            PrefDTO(
                songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true, practiceTempo: nil,
                chordMarks: marks)
        }
        state.applyPref(dto([mark]))
        XCTAssertEqual(state.prefs[id.uuidString]?.marks, [mark])
        state.applyPref(dto(nil))
        XCTAssertEqual(state.prefs[id.uuidString]?.marks, [mark])
        state.applyPref(dto([]))
        XCTAssertNil(state.prefs[id.uuidString]?.marks)
    }

    // MARK: Picking a chord

    func testTheChordPickerOffersTheLikelyChordsAndReadsWhatIsTyped() {
        XCTAssertEqual(ChartEditSession.suggestions(for: "D/F♯", songChords: ["D", "D/F♯", "G", "A", "Bm"]), ["D", "G", "A", "Bm"])
        XCTAssertEqual(ChartEditSession.suggestions(for: "Em7", songChords: ["G", "Em7", "C"]), ["Em", "G", "C"])
        XCTAssertEqual(ChartEditSession.suggestions(for: nil, songChords: Array(repeating: "G", count: 3) + ["C"]), ["G", "C"])
        XCTAssertEqual(ChartEditSession.suggestions(for: nil, songChords: (1...12).map { "C\($0)" }).count, 8)
        XCTAssertEqual(ChartEditSession.typedChord("dsus4"), "Dsus4")
        XCTAssertEqual(ChartEditSession.typedChord(" f#m/a "), "F♯m/A")
        XCTAssertNil(ChartEditSession.typedChord("hello"))
        XCTAssertNil(ChartEditSession.typedChord(""))
        // Written back in the song's key from the key the person reads: a G picked in E is a F in D.
        let spell = ChordDisplay(writtenKey: "D", key: "E")
        XCTAssertEqual(ChordPro.transposed(chord: "G", by: spell.transposition.inverse), "F")
        XCTAssertEqual(ChordPro.transposed(chord: "F♯m/A", by: spell.transposition.inverse), "Em/G")
    }

    /// Done when "the accessibility audit passes in edit mode" (PLS-112): the audit found a syllable a chord cuts off ("lieved.") read on its own,
    /// which is not a word. In edit mode each piece reads as the word it is part of; a chord standing with no words is nothing to VoiceOver.
    func testASyllableUnderAChordReadsAsPartOfItsWordToVoiceOver() {
        let pieces = ChartLineModel("The hour I first be[G]lieved. Hal[D]le[G]lujah [C]").pieces(showingChords: true)
        let spoken = pieces.indices.map { PLChordChart.spokenWord(pieces, at: $0) }
        XCTAssertEqual(
            spoken,
            [
                "The", "hour", "I", "first", "be, start of believed.", "lieved., end of believed.",
                "Hal, start of Hallelujah", "le, in Hallelujah", "lujah, end of Hallelujah", "",
            ])
    }

    // MARK: A line's beats after chord edits (PLS-492 Song fixes: change 19)

    /// Intent (the plan's change 19): "remove a line's beats when its chords change in number or order", so Chord lights never play beats
    /// written for other chords; a chord renamed in place keeps them.
    func testALinesBeatsGoWhenItsChordsChangeInNumberOrOrderAndStayOnARename() {
        let text = "{start_of_verse: Verse}\n[D]Abide with [G]me, fast [A]falls\n{x_beats: 4 2 2}\n{end_of_verse}"
        let song = Song(id: "b", title: "B", artist: "T", key: "D", time: "4/4", bpm: 72, chordPro: text)
        func beats(_ s: ChartEditSession) -> [Int]? { ChordPro.parse(s.song.chordPro).sections.first?.lines.first?.beats }
        let first = InkAnchor(section: 0, line: 0, segment: 0)
        XCTAssertEqual(beats(ChartEditSession(song: song, marks: [], scope: .all)), [4, 2, 2])

        // Rename: same count, same order, so the beats stay.
        var renamed = ChartEditSession(song: song, marks: [], scope: .all)
        renamed.changeChord(ChartChordTarget(anchor: first, chord: "D", mark: nil, offset: 0), to: "Dsus4")
        XCTAssertTrue(renamed.song.chordPro.contains("{x_beats: 4 2 2}"))
        XCTAssertEqual(beats(renamed), [4, 2, 2])

        // Remove one chord, then add one elsewhere: the count matches again, but the old beats must not come back onto other chords.
        var removed = ChartEditSession(song: song, marks: [], scope: .all)
        removed.removeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 1), chord: "G", mark: nil, offset: 11))
        XCTAssertFalse(removed.song.chordPro.contains("x_beats"), "the beats left with the chord")
        removed.addChord("C", at: ChartWordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), offset: 6, text: "with "))
        XCTAssertNil(beats(removed), "three chords again, but not the three the beats were written for")
    }

    func testBeatsNoLongerFitOnlyWhenChordsChangeInNumberOrOrder() {
        func line(_ chords: [String]) -> ChartLineModel { ChartLineModel(chords.map { "[\($0)]x " }.joined()) }
        XCTAssertTrue(ChartEditSession.beatsNoLongerFit(old: line(["D", "G"]), new: line(["D"])))
        XCTAssertTrue(ChartEditSession.beatsNoLongerFit(old: line(["D", "G"]), new: line(["G", "D"])), "a move past another chord")
        XCTAssertFalse(ChartEditSession.beatsNoLongerFit(old: line(["D", "G"]), new: line(["Dsus4", "G"])), "a rename")
        XCTAssertFalse(ChartEditSession.beatsNoLongerFit(old: line(["D", "G"]), new: line(["D", "G"])))
    }
}
