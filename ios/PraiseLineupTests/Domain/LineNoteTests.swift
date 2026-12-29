// typed notes on a line or a section's heading (`LineNoteTests`: a note shows on its line or heading after a
// `{comment}` already there, a teammate's shared note carries their first name, a note whose line is gone moves to
// its section's heading and one whose section is gone leaves, a note never unfolds the repeats, at most 300
// characters, kept across a relaunch, and Save leaves a place's note shared only when every note typed into it was;
// `SyncLineNoteTests`: a note goes up at its place and comes back on this
// person's other device, a leader shares it on a lineup song and a teammate sees it with the leader's name until it
// is unshared, a note deleted while its first send is under way or after that send lost its answer is deleted on the
// server too, a moved note found and deleted on its heading, a heading with its own note and a moved one keeping one
// note on Save, a private note's words saved with a shared note's sent unshared, and a note on a song only this
// device knows sending nothing)

import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.1 C "Notes in songs" and Q17, the plan the captain asked to have built): tapping a line or a section's heading adds a typed
/// note that shows on the chart, only its author sees, the Show notes switch hides, and a chart edit never loses. How a note reaches the server
/// and the team is `SyncLineNoteTests`.
@MainActor
final class LineNoteTests: XCTestCase {
    /// A real chart: two verses and a chorus.
    private let chart = ChordPro.parse(
        """
        {title: Holy}
        {sov: Verse 1}
        [D]Holy, holy, [G]holy
        [D]Lord God Al[A]mighty
        {eov}
        {soc: Chorus}
        [G]Heaven and [D]earth
        {eoc}
        """)
    private var lineCounts: [Int] { chart.sections.map(\.lines.count) }
    private var sections: [ChartSectionModel] { chart.sections.anchoredToChart }

    private func store() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-notes-\(UUID().uuidString)", isDirectory: true), reset: true)
    }

    func testATypedNoteShowsOnItsLineAndAHeadingNoteOnItsSection() {
        let notes = [LineNote(section: 0, line: 1, text: "softly here"), LineNote(section: 1, line: LineNote.heading, text: "build")]
        let shown = LineNotes.apply(notes, to: sections, lineCounts: lineCounts)
        XCTAssertEqual(shown[0].lines[1].note, "softly here")
        XCTAssertNil(shown[0].lines[0].note)
        XCTAssertEqual(shown[1].note, "build")
    }

    func testATypedNoteStandsAfterTheCommentTheChartAlreadyHasThere() {
        var base = sections
        base[0].lines[0].note = "slow"
        let shown = LineNotes.apply([LineNote(section: 0, line: 0, text: "softly")], to: base, lineCounts: lineCounts)
        XCTAssertEqual(shown[0].lines[0].note, "slow · softly")
    }

    func testATeammatesSharedNoteCarriesTheirFirstName() {
        let note = LineNote(section: 0, line: 0, text: "hold the last chord", shared: true, author: "Anna Probe")
        XCTAssertEqual(LineNotes.apply([note], to: sections, lineCounts: lineCounts)[0].lines[0].note, "Anna: hold the last chord")
    }

    func testANoteWhoseLineWasTakenOutMovesToTheStartOfItsSectionAndOneWhoseSectionIsGoneLeaves() {
        let notes = [LineNote(section: 0, line: 7, text: "was on a line that is gone"), LineNote(section: 9, line: 0, text: "was in a section that is gone")]
        let shown = LineNotes.apply(notes, to: sections, lineCounts: lineCounts)
        XCTAssertEqual(shown[0].note, "was on a line that is gone")
        XCTAssertFalse(shown.flatMap(\.lines).contains { $0.note != nil })
    }

    func testANoteOnAVerseDoesNotUnfoldTheRepeatsOfTheChorus() {
        let song = ChordPro.parse("{soc: Chorus}\n[G]Holy\n{eoc}\n{soc: Chorus}\n[G]Holy\n{eoc}")
        let folded = song.sections.anchoredToChart
        let shown = LineNotes.apply([LineNote(section: 0, line: 0, text: "soft")], to: folded, lineCounts: song.sections.map(\.lines.count))
        XCTAssertEqual(shown[1].repeatOf, "Chorus")
        XCTAssertEqual(shown[0].lines[0].note, "soft")
    }

    func testTypingANoteSavesItAndNothingButSpacesDeletesIt() {
        let store = store()
        store.setLineNote("  softly here  ", for: "hymn", section: 0, line: 1)
        XCTAssertEqual(store.lineNote("hymn", section: 0, line: 1)?.text, "softly here")
        store.setLineNote("quieter", for: "hymn", section: 0, line: 1)
        XCTAssertEqual(store.lineNotes("hymn").map(\.text), ["quieter"], "one note to a place")
        store.setLineNote("   ", for: "hymn", section: 0, line: 1)
        XCTAssertEqual(store.lineNotes("hymn"), [])
    }

    func testA300CharacterNoteFitsAndOneLongerIsTooLongToSave() {
        XCTAssertFalse(LineNotes.tooLong(String(repeating: "a", count: 300) + "  "), "300 characters, the limit the plan sets, fit")
        XCTAssertTrue(
            LineNotes.tooLong(String(repeating: "a", count: 200) + "\n" + String(repeating: "b", count: 150)),
            "a heading note and a moved one together can be too long, and then Save waits for the person to shorten it")
    }

    /// Intent (PRD 6.6 rule 3): a private note is shown to nobody else until its author shares it. Save writes every note a place shows into one,
    /// so that one stays shared only when all of them were. Every mix of a heading's own note and three notes whose lines are gone, each
    /// missing, private, shared, or deleted and waiting for the server to hear it.
    func testSaveLeavesAPlacesNoteSharedOnlyWhenEveryNoteItShowedWasShared() {
        let store = store()
        XCTAssertNotNil(store.song("grace"), "the notes move only on a song the store knows")
        let kinds: [(shared: Bool, deleted: Bool)?] = [nil, (false, false), (true, false), (false, true), (true, true)]
        let lines = [LineNote.heading, 90, 91, 92]
        for number in 0..<625 {
            let picks = [number % 5, number / 5 % 5, number / 25 % 5, number / 125].map { kinds[$0] }
            let notes = zip(lines, picks).compactMap { line, kind in
                kind.map {
                    LineNote(
                        section: 0, line: line, text: "note \(line)", noteID: "id \(line)", shared: $0.shared ? true : nil, deleted: $0.deleted ? true : nil)
                }
            }
            store.mutate { $0.lineNotes["grace"] = notes }
            store.setLineNote("everything the field held", for: "grace", section: 0, line: LineNote.heading)
            let live = picks.compactMap { $0 }.filter { !$0.deleted }
            let expected = !live.isEmpty && !live.contains { !$0.shared }
            let left = store.lineNotes("grace")
            XCTAssertEqual(left.map(\.text), ["everything the field held"], "\(notes)")
            XCTAssertEqual(left.first?.shared == true, expected, "\(notes)")
        }
    }

    func testANoteIsKeptOnThisDeviceAcrossARelaunch() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-notes-\(UUID().uuidString)", isDirectory: true)
        let first = Store(directory: dir, reset: true)
        first.setLineNote("softly here", for: "hymn", section: 1, line: LineNote.heading)
        XCTAssertEqual(Store(directory: dir).lineNote("hymn", section: 1, line: LineNote.heading)?.text, "softly here")
    }

    func testTheShownSectionsCarryTheNotesOnlyOfTheSongTheyAreOn() {
        let store = store()
        store.setLineNote("softly", for: "hymn", section: 0, line: 0)
        let song = Song(id: "hymn", title: "Holy", artist: "", key: "D", time: "4/4", bpm: 80, chordPro: "{sov: Verse 1}\n[D]Holy\n{eov}")
        XCTAssertEqual(store.withLineNotes(song.chart.sections.anchoredToChart, for: song)[0].lines[0].note, "softly")
        let other = Song(id: "other", title: "Other", artist: "", key: "D", time: "4/4", bpm: 80, chordPro: "{sov: Verse 1}\n[D]Holy\n{eov}")
        XCTAssertNil(store.withLineNotes(other.chart.sections.anchoredToChart, for: other)[0].lines[0].note)
    }
}
