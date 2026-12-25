import XCTest

@testable import ChordDiagrams
@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-277, PRD 6.1 C "Diagram strip"): an optional strip above the chart shows a diagram for every chord in the song, following
/// capo and key, switched in the Display sheet and remembered per song.
@MainActor
final class ChordDiagramStripTests: XCTestCase {
    private let sections = ChordPro.parse("{start_of_verse}\n[G]Amazing [C]grace [G]how [D/F#]sweet\n{end_of_verse}\n").sections

    func testStripHasEachChordOnceInOrderOfAppearance() {
        let names = ChordDiagramStrip.names(in: sections, display: ChordDisplay(writtenKey: "G", key: "G"))
        XCTAssertEqual(names, ["G", "C", "D/F♯"])
        XCTAssertTrue(names.allSatisfy { !ChordShapes.shared.shapes(forName: $0).isEmpty }, "each has a bundled diagram")
    }

    func testStripFollowsKeyAndCapo() {
        XCTAssertEqual(ChordDiagramStrip.names(in: sections, display: ChordDisplay(writtenKey: "G", key: "A")), ["A", "D", "E/G♯"])
        XCTAssertEqual(
            ChordDiagramStrip.names(in: sections, display: ChordDisplay(writtenKey: "G", key: "A", capo: 2)), ["G", "C", "D/F♯"],
            "with a capo the strip shows the shapes to play")
    }

    func testStrikedChordGetsNoDiagram() {
        var struck = sections
        struck[0].lines[0].segments[1].mark = .strike
        XCTAssertEqual(ChordDiagramStrip.names(in: struck, display: ChordDisplay(writtenKey: "G", key: "G")), ["G", "D/F♯"])
    }

    func testSwitchIsRememberedPerSong() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-diag-\(UUID().uuidString)")
        let store = Store(directory: dir)
        XCTAssertNotEqual(store.prefs("holy").showDiagrams, true, "off until switched on")
        store.update("holy") { $0.showDiagrams = true }
        let again = Store(directory: dir)
        XCTAssertEqual(again.prefs("holy").showDiagrams, true)
        XCTAssertNotEqual(again.prefs("grace").showDiagrams, true, "another song is unaffected")
    }

    func testSwitchSyncsWithThePrefs() {
        var state = SavedState()
        var p = SongPrefs()
        p.showDiagrams = true
        XCTAssertEqual(state.prefBody(p).showDiagrams, true)
        let id = UUID()
        state.applyPref(
            PrefDTO(
                songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true,
                practiceTempo: nil, chordMarks: nil, addedChords: nil, showDiagrams: true))
        XCTAssertEqual(state.prefs[id.uuidString]?.showDiagrams, true)
        state.applyPref(
            PrefDTO(
                songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true,
                practiceTempo: nil, chordMarks: nil, addedChords: nil))
        XCTAssertEqual(state.prefs[id.uuidString]?.showDiagrams, true, "a server that does not know the field leaves it")
    }
}
