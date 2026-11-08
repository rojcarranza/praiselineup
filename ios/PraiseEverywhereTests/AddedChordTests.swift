import XCTest
@testable import PraiseEverywhere

/// Intent (PLS-171, the captain's ask): "i want to add chords but i cant" - a chord such as F#m added over a word of the song, on the person's own
/// chart alone or for everyone. Done when a chord added for me sits over its word without adding or renumbering a segment, leaves the team's
/// ChordPro as it was, follows the team's later changes to its line and the key, travels with the song's prefs, and one added for everyone
/// writes the ChordPro typing it would.
@MainActor
final class AddedChordTests: XCTestCase {
    /// The captain's chorus: "Father, You are King over the flood" has no chord over "God" in the line below it.
    private var still: Song {
        Song(id: "still", title: "Still", artist: "Reuben Morgan", key: "A", time: "4/4", bpm: 70, chordPro: """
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
        // Editing the team's line in a session reconciles the person's chords too.
        var session = ChartEditSession(song: song, marks: [], added: added, scope: .all)
        session.editWord(godTarget(song), to: "Lord")
        XCTAssertTrue(session.added.isEmpty)
    }

    func testAnAddedChordMovesWithTheKeyAndTravelsWithThePrefs() throws {
        let added = [AddedChord(sectionIndex: 0, lineIndex: 1, offset: 20, chord: "F♯m", word: "God")]
        XCTAssertEqual(AddedChords.transposed(added, from: "A", to: "A"), added)
        XCTAssertEqual(AddedChords.transposed(added, from: "A", to: "B").first?.chord, "G#m")

        let store = ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pe-added-\(UUID().uuidString)"))
        var prefs = SongPrefs(); prefs.addedChords = added
        XCTAssertEqual(store.state.prefBody(prefs).addedChords, added)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(added[0])) as? [String: Any]
        XCTAssertEqual(json?["sectionIndex"] as? Int, 0); XCTAssertEqual(json?["lineIndex"] as? Int, 1)
        XCTAssertEqual(json?["offset"] as? Int, 20); XCTAssertEqual(json?["chord"] as? String, "F♯m"); XCTAssertEqual(json?["word"] as? String, "God")

        // Another device's answer sets them; a server that does not send them leaves the device's alone; an empty list clears them.
        let id = UUID()
        var state = store.state
        func dto(_ added: [AddedChord]?) -> PrefDTO {
            PrefDTO(songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true, practiceTempo: nil, chordMarks: nil, addedChords: added)
        }
        state.applyPref(dto(added))
        XCTAssertEqual(state.prefs[id.uuidString]?.addedChords, added)
        state.applyPref(dto(nil))
        XCTAssertEqual(state.prefs[id.uuidString]?.addedChords, added)
        state.applyPref(dto([]))
        XCTAssertNil(state.prefs[id.uuidString]?.addedChords)
    }

    func testEditChartOpensOnTheSideUsedLastOnThisDevice() {
        let suite = UserDefaults(suiteName: "pe-added-\(UUID().uuidString)")!
        XCTAssertEqual(DisplaySettings(defaults: suite).lastEditScope, .me, "a fresh device opens on Just for me")
        DisplaySettings(defaults: suite).lastEditScope = .all
        XCTAssertEqual(DisplaySettings(defaults: suite).lastEditScope, .all)
    }
}
