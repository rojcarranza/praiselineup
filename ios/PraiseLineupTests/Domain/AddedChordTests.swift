import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-171, the captain's ask): "i want to add chords but i cant" - a chord such as F#m added over a word of the song, on the person's own
/// chart alone or for everyone. Done when a chord added for me sits over its word without adding or renumbering a segment, leaves the team's
/// ChordPro as it was, follows the team's later changes to its line and the key, travels with the song's prefs, and one added for everyone
/// writes the ChordPro typing it would.
@MainActor
final class AddedChordTests: XCTestCase {
    /// The captain's chorus: "Father, You are King over the flood" has no chord over "God" in the line below it.
    private var still: Song {
        Song(
            id: "still", title: "Still", artist: "Reuben Morgan", key: "A", time: "4/4", bpm: 70,
            chordPro: """
                {start_of_chorus: Chorus 1B}
                [A/C#]Father, You are [D]King o[E]ver the [Asus]flood[A]
                [E/G#]I will be [D2]still and know You are God
                {end_of_chorus}
                """)
    }

    private func anchor(_ s: Int, _ l: Int, _ seg: Int) -> InkAnchor { InkAnchor(section: s, line: l, segment: seg) }
    private func godTarget(_ song: Song) -> ChartWordTarget {
        let line = song.chart.sections[0].lines[1]
        let offset = line.lyrics.range(of: "God").map { line.lyrics.distance(from: line.lyrics.startIndex, to: $0.lowerBound) }!
        return ChartWordTarget(anchor: anchor(0, 1, 1), offset: offset, text: "God")
    }

    func testAnAddedChordSitsOverItsWordWithoutTouchingTheTeamsChart() {
        let song = still
        var session = ChartEditSession(song: song, marks: [], scope: .me)
        session.addPersonalChord("F♯m", at: godTarget(song))
        XCTAssertEqual(session.added.map(\.chord), ["F♯m"])
        XCTAssertEqual(session.added.first?.word, "God")
        XCTAssertEqual(session.song.chordPro, song.chordPro, "Just for me never writes the team's ChordPro")
        XCTAssertTrue(session.marksChanged)
        XCTAssertFalse(session.songChanged)

        let before = song.chart.sections[0].lines[1]
        let shown = AddedChords.apply(session.added, to: song.chart.sections)[0].lines[1]
        XCTAssertEqual(shown.segments, before.segments, "no segment is added or renumbered, so ink and marks keep their places")
        let god = shown.pieces(showingChords: true).first { $0.text.hasPrefix("God") }
        XCTAssertEqual(god?.chord, "F♯m")
        XCTAssertEqual(god?.mark, .added)
        XCTAssertNil(before.pieces(showingChords: true).first { $0.text.hasPrefix("God") }?.chord, "the team's line has nothing over God")
        XCTAssertEqual(song.chart.sections[0].lines[1].segments.count, shown.segments.count)

        // Another chord over the same word replaces it; Remove takes it away; Undo and Redo step through.
        session.addPersonalChord("B", at: godTarget(song))
        XCTAssertEqual(session.added.map(\.chord), ["B"])
        session.removePersonalChord(ChartChordTarget(anchor: anchor(0, 1, 1), chord: "B", mark: .added, offset: godTarget(song).offset))
        XCTAssertTrue(session.added.isEmpty)
        session.undo()
        XCTAssertEqual(session.added.map(\.chord), ["B"])
    }

    func testAChordAddedForEveryoneWritesTheChordProTypingItWould() {
        let song = still
        var session = ChartEditSession(song: song, marks: [], scope: .all)
        session.addChord("F#m", at: godTarget(song))
        XCTAssertEqual(session.song.chordPro, song.chordPro.replacingOccurrences(of: "know You are God", with: "know You are [F#m]God"))
        XCTAssertTrue(session.added.isEmpty)
    }

    func testAnAddedChordFollowsItsWordWhenTheTeamChangesTheLine() {
        let song = still
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: godTarget(song).offset, chord: "F♯m", word: "God")]
        // The team adds a chord earlier in the line: the offset stays, as chords do not move words.
        var changed = song
        changed.chordPro = song.chordPro.replacingOccurrences(of: "I will be", with: "I will [G]be")
        XCTAssertEqual(AddedChords.reconcile(added, with: changed.chart.sections), added)
        // The team rewrites the words before it: the chord moves along with "God".
        changed.chordPro = song.chordPro.replacingOccurrences(of: "I will be", with: "Oh I will surely be")
        let moved = AddedChords.reconcile(added, with: changed.chart.sections)
        XCTAssertEqual(moved.count, 1)
        XCTAssertEqual(moved.first?.offset, godTarget(changed).offset)
        // The word is gone, or the team put a chord over it: the person's chord goes.
        changed.chordPro = song.chordPro.replacingOccurrences(of: "God", with: "Lord")
        XCTAssertTrue(AddedChords.reconcile(added, with: changed.chart.sections).isEmpty)
        changed.chordPro = song.chordPro.replacingOccurrences(of: "are God", with: "are [Bm]God")
        XCTAssertTrue(AddedChords.reconcile(added, with: changed.chart.sections).isEmpty)
        // Editing the word under the person's chord is refused, so Save cannot drop the chord (PLS-374); another change on the line keeps it.
        var session = ChartEditSession(song: song, marks: [], added: added, scope: .all)
        XCTAssertFalse(session.editWord(godTarget(song), to: "Lord"))
        XCTAssertEqual(session.added, added)
    }

    func testAnAddedChordMovesWithTheKeyAndTravelsWithThePrefs() throws {
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: 20, chord: "F♯m", word: "God")]
        XCTAssertEqual(AddedChords.transposed(added, from: "A", to: "A"), added)
        XCTAssertEqual(AddedChords.transposed(added, from: "A", to: "B").first?.chord, "G#m")

        let store = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-added-\(UUID().uuidString)"))
        var prefs = SongPrefs()
        prefs.addedChords = added
        XCTAssertEqual(store.state.prefBody(prefs).addedChords, added)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(added[0])) as? [String: Any]
        XCTAssertEqual(json?["sectionIndex"] as? Int, 0)
        XCTAssertEqual(json?["lineIndex"] as? Int, 1)
        XCTAssertEqual(json?["offset"] as? Int, 20)
        XCTAssertEqual(json?["chord"] as? String, "F♯m")
        XCTAssertEqual(json?["word"] as? String, "God")

        // Another device's answer sets them; a server that does not send them leaves the device's alone; an empty list clears them.
        let id = UUID()
        var state = store.state
        func dto(_ added: [AddedChord]?) -> PrefDTO {
            PrefDTO(
                songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true, practiceTempo: nil,
                chordMarks: nil, addedChords: added)
        }
        state.applyPref(dto(added))
        XCTAssertEqual(state.prefs[id.uuidString]?.addedChords, added)
        state.applyPref(dto(nil))
        XCTAssertEqual(state.prefs[id.uuidString]?.addedChords, added)
        state.applyPref(dto([]))
        XCTAssertNil(state.prefs[id.uuidString]?.addedChords)
    }

    func testEditChartOpensOnTheSideUsedLastOnThisDevice() {
        let suite = UserDefaults(suiteName: "pl-added-\(UUID().uuidString)")!
        XCTAssertEqual(DisplaySettings(defaults: suite).lastEditScope, .me, "a fresh device opens on Just for me")
        DisplaySettings(defaults: suite).lastEditScope = .all
        XCTAssertEqual(DisplaySettings(defaults: suite).lastEditScope, .all)
    }

    // MARK: The rule for the two sides (PLS-374, machine 1)

    /// Fault 1: someone who cannot save a change to the team's song is refused Edit the word, on either side, and nothing is drafted.
    func testASessionWithoutTeamPermissionRefusesEditTheWord() {
        let song = still
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: false)
        XCTAssertEqual(session.scope, .me, "no permission opens on Just for me")
        XCTAssertFalse(session.setSide(.all), "For everyone is refused")
        XCTAssertEqual(session.scope, .me)
        XCTAssertFalse(session.allows(.editWord, word: godTarget(song)))
        XCTAssertFalse(session.editWord(godTarget(song), to: "Lord"))
        XCTAssertFalse(session.hasChanges)
        XCTAssertFalse(session.addChord("F#m", at: godTarget(song)), "a team chord is refused too")
        XCTAssertEqual(session.song, song)
    }

    /// PLS-767 far_tempo: only someone who may change the team's chart, on For everyone, is shown both tempos of a chart left unlit; a member or
    /// Just for me is not.
    func testOnlyAPersonWhoMayChangeTheChartOnForEveryoneSeesTheTempos() {
        let song = still
        XCTAssertTrue(ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true).allows(.seeTempo))
        XCTAssertFalse(ChartEditSession(song: song, marks: [], scope: .me, mayChangeTeam: true).allows(.seeTempo), "Just for me is not the team's chart")
        XCTAssertFalse(ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: false).allows(.seeTempo), "a member may not change it")
    }

    /// Fault 3: a leader on Just for me cannot change the team's words; the only change a word offers there is a chord of their own.
    func testAWordOnJustForMeOffersOnlyAddAChord() {
        let song = still
        var session = ChartEditSession(song: song, marks: [], scope: .me, mayChangeTeam: true)
        let word = godTarget(song)
        XCTAssertTrue(session.allows(.addMine))
        XCTAssertFalse(session.allows(.editWord, word: word))
        XCTAssertFalse(session.allows(.addChord))
        XCTAssertFalse(session.editWord(word, to: "Lord"))
        XCTAssertEqual(session.song.chordPro, song.chordPro)
        XCTAssertFalse(session.songChanged)
        XCTAssertTrue(session.setSide(.all))
        XCTAssertTrue(session.allows(.editWord, word: word))
        XCTAssertTrue(session.editWord(word, to: "Lord"))
        XCTAssertTrue(session.songChanged)
    }

    /// Fault 2: a word that carries the person's own added chord cannot be edited, so the chord is never deleted by Save.
    func testAWordWithMyOwnChordCannotBeEdited() {
        let song = still
        let word = godTarget(song)
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: word.offset, chord: "F♯m", word: "God")]
        var session = ChartEditSession(song: song, marks: [], added: added, scope: .all, mayChangeTeam: true)
        XCTAssertFalse(session.allows(.editWord, word: word))
        XCTAssertFalse(session.editWord(word, to: "Lord"))
        XCTAssertEqual(session.added, added, "the added chord stands")
        XCTAssertFalse(session.hasChanges)
    }

    /// An invented song whose second line has no team chord over "lantern", where the person keeps a chord of their own.
    private var harbour: Song {
        Song(
            id: "harbour", title: "Harbour", artist: "Test", key: "G", time: "4/4", bpm: 80,
            chordPro: """
                {start_of_verse: Verse 1}
                [G]Tide comes [C]in across the [D]bay
                [Em]Light the lantern by the door
                {end_of_verse}
                """)
    }

    private func lanternTarget(_ song: Song) -> ChartWordTarget {
        let line = song.chart.sections[0].lines[1]
        let offset = line.lyrics.range(of: "lantern").map { line.lyrics.distance(from: line.lyrics.startIndex, to: $0.lowerBound) }!
        return ChartWordTarget(anchor: anchor(0, 1, 0), offset: offset, text: "lantern ")
    }

    /// A team chord moved onto a word with the person's own added chord is refused, so Save cannot drop that chord.
    func testATeamChordCannotMoveOntoMyOwnChord() {
        let song = harbour
        let word = lanternTarget(song)
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: word.offset, chord: "Am", word: "lantern")]
        var session = ChartEditSession(song: song, marks: [], added: added, scope: .all, mayChangeTeam: true)
        let team = ChartChordTarget(anchor: anchor(0, 0, 0), chord: "G", mark: nil, offset: 0)
        session.send(.startMove(team))
        XCTAssertFalse(session.allows(.moveChord, word: word))
        XCTAssertFalse(session.moveChord(team, to: word))
        XCTAssertEqual(session.added, added, "the added chord stands")
        XCTAssertEqual(session.song, song)
        XCTAssertFalse(session.hasChanges)
    }

    /// A team chord added to a word with the person's own added chord is refused, so Save cannot drop that chord.
    func testATeamChordCannotBeAddedOverMyOwnChord() {
        let song = harbour
        let word = lanternTarget(song)
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: word.offset, chord: "Am", word: "lantern")]
        var session = ChartEditSession(song: song, marks: [], added: added, scope: .all, mayChangeTeam: true)
        XCTAssertFalse(session.allows(.addChord, word: word))
        XCTAssertFalse(session.addChord("D", at: word))
        XCTAssertEqual(session.added, added, "the added chord stands")
        XCTAssertEqual(session.song, song)
        XCTAssertFalse(session.hasChanges)
    }

    /// Fault 4: a chord on its way to another word ends when the side changes, so a later chord tap cannot move the team's chord.
    func testAChordMoveEndsWhenTheSideChanges() {
        let song = still
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        let chord = ChartChordTarget(anchor: anchor(0, 1, 0), chord: "E/G♯", mark: nil, offset: 0)
        session.send(.tapChord(chord))
        XCTAssertEqual(session.selected, anchor(0, 1, 0))
        session.send(.startMove(chord))
        session.setSide(.me)
        XCTAssertNil(session.moving)
        XCTAssertNil(session.selected)
        // Even a move set by hand on Just for me is refused.
        session.send(.startMove(ChartChordTarget(anchor: anchor(0, 1, 0), chord: "E/G♯", mark: nil, offset: 0)))
        XCTAssertFalse(session.moveChord(session.moving!, to: godTarget(song)))
        XCTAssertEqual(session.song.chordPro, song.chordPro)
    }

    /// PLS-400 candidate 4, fault 1: Undo, Redo, Revert and Restore end a chord move, so the next tap does not move the wrong chord.
    func testUndoRedoRevertAndRestoreEndAChordMove() {
        let song = still
        let chord = ChartChordTarget(anchor: anchor(0, 1, 0), chord: "E/G♯", mark: nil, offset: 0)
        let word = godTarget(song)
        for step in ["undo", "redo", "revert", "restore"] {
            var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
            session.addChord("D", at: word)
            if step == "redo" { session.undo() }
            session.send(.startMove(chord))
            XCTAssertNotNil(session.moving, step)
            switch step {
            case "undo": session.undo()
            case "redo": session.redo()
            case "revert": session.revert()
            default: session.restore(song)
            }
            XCTAssertNil(session.moving, "\(step) ends the move")
            XCTAssertEqual(session.focus, .none, step)
            session.send(.tapWord(word))
            XCTAssertEqual(session.focus, .picking(.add(word)), "\(step): the next word tap opens the picker, not a move")
        }
    }

    /// PLS-400 candidate 4, fault 3: a picker on its way is dropped when anything else happens first (Done, another tap, Undo).
    func testASheetOnItsWayDoesNotOpenAfterSomethingElseHappens() {
        let song = still
        let chord = ChartChordTarget(anchor: anchor(0, 1, 0), chord: "E/G♯", mark: nil, offset: 0)
        let word = godTarget(song)
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        session.send(.tapChord(chord))
        session.send(.switchTo(.picking(.change(chord))))
        XCTAssertEqual(session.focus, .none)
        session.send(.arrive)
        XCTAssertEqual(session.focus, .picking(.change(chord)))
        // The person taps elsewhere in the gap: the picker no longer arrives.
        session.send(.close)
        session.send(.tapChord(chord))
        session.send(.switchTo(.picking(.change(chord))))
        session.send(.tapWord(word))
        session.send(.close)
        session.send(.arrive)
        XCTAssertEqual(session.focus, .none)
        // A late arrive with nothing on its way does nothing.
        session.send(.arrive)
        XCTAssertEqual(session.focus, .none)
    }
}
