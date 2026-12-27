import PencilKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (issue #782, the bug this fixes): a key chosen for a minor-key song before the Key sheet offered minor keys was saved as a major
/// name, such as "G" on We Three Kings (written in Em). The chart plays it as Gm, so the person's own key, a team's setlist key and the
/// drawings kept under "G" read and show as Gm without anyone choosing again. Expected keys and chords are written by hand from the chart.
@MainActor
final class MinorKeyNamesTests: XCTestCase {
    private func kings(_ store: Store) throws -> Song {
        let song = try XCTUnwrap(store.song("three-kings"))
        XCTAssertEqual(song.key, "Em", "We Three Kings is not written in the key this test expects")
        return song
    }

    private func drawing(_ x: CGFloat) -> InkGroup {
        let points = [CGPoint(x: x, y: 0), CGPoint(x: x + 5, y: 5)].enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) / 10, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
        return InkGroup(anchor: InkAnchor(section: 0, line: 1, segment: 2), drawing: PKDrawing(strokes: [stroke]).dataRepresentation())
    }

    func testAPersonsKeySavedAsAMajorNameReadsAsTheMinorKeyTheChartPlays() throws {
        let store = Store(directory: nil)
        let song = try kings(store)
        store.update(song.id) { $0.key = "G" }
        XCTAssertEqual(song.chartKey(store.prefs(song.id)), "Gm")
        XCTAssertEqual(
            ["Em", "Bm", "G", "D", "B7"].map(ChordDisplay(writtenKey: song.key, key: song.chartKey(store.prefs(song.id))).name(for:)),
            ["Gm", "Dm", "B♭", "F", "D7"], "the key named is not the one the chords are in")
        // The song's own key saved as "E" is the key it is written in, so the chart reads as the team's.
        store.update(song.id) { $0.key = "E" }
        XCTAssertEqual(song.chartKey(store.prefs(song.id)), "Em")
        // A song in a major key keeps the major key chosen for it.
        let grace = try XCTUnwrap(store.song("grace"))
        store.update(grace.id) { $0.key = "A" }
        XCTAssertEqual(grace.chartKey(store.prefs(grace.id)), "A")
    }

    func testATeamKeySavedAsAMajorNameReadsAsTheMinorKeyOnTheSetlist() throws {
        let store = Store(directory: nil)
        let library = try kings(store)
        let sunday = store.nextDate.id
        var lineup = store.lineup(for: sunday)
        lineup.entries.append(LineupEntry(songID: library.id, key: "G"))
        store.saveLineup(lineup, for: sunday)
        let played = try XCTUnwrap(store.lineup.first { $0.id == library.id })
        XCTAssertEqual(played.key, "Gm", "the setlist and stage mode name the team's key as a major key")
        XCTAssertEqual(Set(played.chart.chords), ["Gm", "Dm", "Bb", "F", "D7"], "the date's chart is not in G minor")
        XCTAssertEqual(store.song(library.id), library, "the song in the library keeps its own key")

        // The team's key saved as "E" is the song's own key: the date plays the chart as written.
        lineup.entries[lineup.entries.count - 1].key = "E"
        store.saveLineup(lineup, for: sunday)
        let asWritten = try XCTUnwrap(store.lineup.first { $0.id == library.id })
        XCTAssertEqual(asWritten.key, "Em")
        XCTAssertEqual(asWritten.chordPro, library.chordPro)
    }

    func testADrawingKeptUnderAKeySavedAsAMajorNameShowsOnTheChartInThatMinorKey() {
        let store = Store(directory: nil)
        let first = drawing(0)
        let second = drawing(20)
        store.setInk([first], for: "three-kings", key: "G", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.ink("three-kings", key: "Gm", capo: 0, lyricsOnly: false)?.groups, [first], "the drawing does not show on the chart in Gm")
        XCTAssertNil(store.otherInk("three-kings", key: "Gm", capo: 0, lyricsOnly: false), "the chart offers the drawing as made in another key")
        // Drawing more in Gm adds to that drawing; no second drawing starts beside it.
        store.setInk([first, second], for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.inkLayers("three-kings").map(\.groups), [[first, second]])
        // In another key it stays hidden, and the way back names the key as the chart plays it.
        XCTAssertNil(store.ink("three-kings", key: "Am", capo: 0, lyricsOnly: false))
        XCTAssertEqual(store.otherInk("three-kings", key: "Am", capo: 0, lyricsOnly: false).map { KeyNames.inMode($0.key, of: "Em") }, "Gm")
        // A teammate's drawing shared under "G" shows on the chart in Gm too.
        store.setSharedInk(
            [InkLayer(key: "G", capo: 0, lyricsOnly: false, groups: [first], noteID: "note-1", shared: true, author: "Anna Visser")], for: "three-kings")
        XCTAssertEqual(store.sharedInk("three-kings", key: "Gm", capo: 0, lyricsOnly: false).map(\.groups), [[first]])
    }

    /// Earlier versions kept a drawing under "G" and another under "Gm" on the same chart apart: both show, and the person's next change
    /// folds them into one layer whose old note the outbox then deletes.
    func testDrawingsKeptUnderBothNamesOfOneKeyShowTogetherAndFoldIntoOne() {
        let store = Store(directory: nil)
        let first = drawing(0)
        let second = drawing(20)
        let third = drawing(40)
        store.mutate {
            $0.ink = [
                "three-kings": [
                    InkLayer(key: "G", capo: 0, lyricsOnly: false, groups: [first], noteID: "note-g"),
                    InkLayer(key: "Gm", capo: 0, lyricsOnly: false, groups: [second], noteID: "note-gm"),
                ]
            ]
        }
        XCTAssertEqual(store.ink("three-kings", key: "Gm", capo: 0, lyricsOnly: false)?.groups, [second, first], "one of the two drawings is hidden")
        XCTAssertNil(store.otherInk("three-kings", key: "Gm", capo: 0, lyricsOnly: false))

        store.setInk([second, first, third], for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        let layers = store.inkLayers("three-kings")
        XCTAssertEqual(layers.first { $0.key == "Gm" }?.groups, [second, first, third])
        XCTAssertEqual(layers.first { $0.key == "Gm" }?.noteID, "note-gm")
        XCTAssertEqual(layers.first { $0.key == "G" }?.groups, [], "the drawing under G is not folded into the one under Gm")
        XCTAssertEqual(layers.first { $0.key == "G" }?.noteID, "note-g", "the note under G is forgotten before the server deletes it")

        store.forgetInkNote(for: "three-kings", key: "G", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.inkLayers("three-kings").map(\.key), ["Gm"])
        XCTAssertEqual(store.inkLayers("three-kings").first?.noteID, "note-gm", "forgetting the note under G touched the layer under Gm")
    }

    /// Intent (PRD 6.6 rule 3): a private drawing is shown to nobody else until its author shares it. The person's next change folds what the
    /// view shows into one layer, so that one stays shared only when every drawing in it was. Every mix of a layer under "G" and one under
    /// "Gm", each missing, private, shared, or erased and waiting for the server to hear it.
    func testDrawingLeavesTheViewSharedOnlyWhenEveryDrawingItShowedWasShared() {
        let kinds: [(shared: Bool, erased: Bool)?] = [nil, (false, false), (true, false), (false, true), (true, true)]
        let store = Store(directory: nil)
        let added = drawing(40)
        for g in kinds {
            for gm in kinds {
                let layers = [("G", g, 0.0), ("Gm", gm, 20.0)].compactMap { key, kind, x in
                    kind.map {
                        InkLayer(
                            key: key, capo: 0, lyricsOnly: false, groups: $0.erased ? [] : [drawing(x)], noteID: "note-\(key)",
                            lineupSongID: $0.shared ? "lineup-song-1" : nil, shared: $0.shared)
                    }
                }
                store.mutate { $0.ink = ["three-kings": layers] }
                let live = [g, gm].compactMap { $0 }.filter { !$0.erased }
                let expected = !live.isEmpty && !live.contains { !$0.shared }
                let shown = store.ink("three-kings", key: "Gm", capo: 0, lyricsOnly: false)
                XCTAssertEqual(shown?.shared == true, expected, "the Share switch, for G \(String(describing: g)) and Gm \(String(describing: gm))")
                let all = (shown?.groups ?? []) + [added]
                store.setInk(all, for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
                let kept = store.inkLayers("three-kings").filter { !$0.groups.isEmpty }
                XCTAssertEqual(kept.map(\.groups), [all], "the view keeps one drawing")
                XCTAssertEqual(kept.first?.shared == true, expected, "after drawing, for G \(String(describing: g)) and Gm \(String(describing: gm))")
            }
        }
    }

    /// Intent (PRD 6.1, "Undo brings it back, including its Share drawing setting"), before the phone has sent the Clear; a drawing made
    /// after the Clear is a new one and stays private, also when Redo brings it back.
    func testUndoOfAClearNotYetSentSharesTheDrawingAgainAndTheNewOneStaysPrivate() {
        let store = Store(directory: nil)
        let old = drawing(0)
        let new = drawing(20)
        store.mutate {
            $0.ink = [
                "three-kings": [InkLayer(key: "Gm", capo: 0, lyricsOnly: false, groups: [old], noteID: "note-gm", lineupSongID: "lineup-song-1", shared: true)]
            ]
        }
        func shown() -> InkLayer? { store.ink("three-kings", key: "Gm", capo: 0, lyricsOnly: false) }
        store.clearInk(for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        store.drawInk([new], for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        XCTAssertNotEqual(shown()?.shared, true, "the new drawing took the cleared one's share")
        store.undoInk(for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        store.undoInk(for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        XCTAssertEqual(shown()?.groups, [old])
        XCTAssertEqual(shown()?.shared, true, "Undo of Clear did not bring the share back")
        store.redoInk(for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        store.redoInk(for: "three-kings", key: "Gm", capo: 0, lyricsOnly: false)
        XCTAssertEqual(shown()?.groups, [new])
        XCTAssertNotEqual(shown()?.shared, true, "Redo shared the private drawing")
    }
}
