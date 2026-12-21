// Undo, Redo and Clear for a drawing (`InkStepsTests`: Undo and Redo step one line at a time, a new line after Undo
// drops Redo, the oldest of more than 50 steps fall off, each key, capo, view and song keeps its own steps until the
// song page closes, a drawing changed from elsewhere voids them, and Clear then Undo brings every mark back)

import PencilKit
import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Intent (PLS-461, the captain: "i can't revert into clean state, let's have a feature to undo what i draw"): Undo, Redo and Clear take back
/// a drawing step by step, from how it stood when the song page opened, in the key, capo and view showing. The steps are the app's own value in
/// Domain, so they survive the chart being laid out again; every change they make goes through the store's setInk.
@MainActor
final class InkStepsTests: XCTestCase {
    private let song = "song", key = "A"
    private let anchor = InkAnchor(section: 0, line: 0, segment: 0)

    /// A group holding one real PencilKit stroke, `n` lines down.
    private func line(_ n: Int) -> InkGroup {
        let points = [CGPoint(x: 0, y: CGFloat(n) * 10), CGPoint(x: 8, y: CGFloat(n) * 10 + 2)].enumerated().map { i, p in
            PKStrokePoint(location: p, timeOffset: Double(i) / 10, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 1)))
        return InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: n), drawing: PKDrawing(strokes: [stroke]).dataRepresentation())
    }

    private func strokes(_ store: ChurchStore, key: String = "A") -> Int {
        (store.ink(song, key: key, capo: 0, lyricsOnly: false)?.groups ?? []).reduce(0) { $0 + ((try? PKDrawing(data: $1.drawing).strokes.count) ?? 0) }
    }

    private func draw(_ store: ChurchStore, _ lines: [InkGroup], key: String = "A") {
        store.drawInk(lines, for: song, key: key, capo: 0, lyricsOnly: false)
    }

    @discardableResult private func undo(_ store: ChurchStore) -> Bool { store.undoInk(for: song, key: key, capo: 0, lyricsOnly: false) }
    @discardableResult private func redo(_ store: ChurchStore) -> Bool { store.redoInk(for: song, key: key, capo: 0, lyricsOnly: false) }

    func testUndoStepsBackOneLineAtATimeAndRedoForward() {
        let store = ChurchStore(directory: nil)
        let (a, b, c) = (line(1), line(2), line(3))
        draw(store, [a])
        draw(store, [a, b])
        draw(store, [a, b, c])
        XCTAssertEqual(strokes(store), 3)
        undo(store)
        XCTAssertEqual(strokes(store), 2)
        undo(store)
        undo(store)
        XCTAssertEqual(strokes(store), 0, "Undo reaches back to the drawing as it stood when the song page opened")
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertFalse(undo(store))
        redo(store)
        redo(store)
        redo(store)
        XCTAssertEqual(strokes(store), 3)
        XCTAssertFalse(store.canRedoInk(song, key: key, capo: 0, lyricsOnly: false))
    }

    func testANewLineAfterUndoDropsWhatWasUndone() {
        let store = ChurchStore(directory: nil)
        let (a, b, c) = (line(1), line(2), line(3))
        draw(store, [a])
        draw(store, [a, b])
        undo(store)
        XCTAssertTrue(store.canRedoInk(song, key: key, capo: 0, lyricsOnly: false))
        draw(store, [a, c])
        XCTAssertFalse(store.canRedoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertEqual(strokes(store), 2)
    }

    func testOnlyTheLastFiftyStepsAreKept() {
        let store = ChurchStore(directory: nil)
        var all: [InkGroup] = []
        for n in 1...60 {
            all.append(line(n))
            draw(store, all)
        }
        var steps = 0
        while undo(store) { steps += 1 }
        XCTAssertEqual(steps, InkSteps.limit)
        XCTAssertEqual(strokes(store), 10, "the oldest ten steps fell off")
    }

    func testStepsEndWhenTheViewChangesOrTheSongPageCloses() {
        let store = ChurchStore(directory: nil)
        draw(store, [line(1)])
        draw(store, [line(1), line(2)])
        XCTAssertTrue(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertFalse(store.canUndoInk(song, key: "B", capo: 0, lyricsOnly: false), "another key has no steps")
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: true), "another view has no steps")
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 2, lyricsOnly: false), "another capo has no steps")
        XCTAssertFalse(store.canUndoInk("other", key: key, capo: 0, lyricsOnly: false), "another song has no steps")
        store.endInkSteps()
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertEqual(strokes(store), 2, "forgetting the steps leaves the drawing as it is")
    }

    /// Intent (PLS-492 change 16, drawing-undo-lifetime): Clear promises Undo until the person leaves the song, so a key, capo or Lyrics round
    /// trip while drawing keeps each place's steps; only closing the song page ends them.
    func testStepsSurviveAKeyCapoOrViewRoundTripAndEndOnlyWhenTheSongPageCloses() {
        let store = ChurchStore(directory: nil)
        let (a, b) = (line(1), line(2))
        draw(store, [a])
        draw(store, [a, b])
        store.clearInk(for: song, key: key, capo: 0, lyricsOnly: false)
        // A round trip through another key, another capo and the Lyrics view, each drawn in, as a person tapping the dock would.
        store.drawInk([b], for: song, key: "B", capo: 0, lyricsOnly: false)
        store.drawInk([b], for: song, key: key, capo: 2, lyricsOnly: false)
        store.drawInk([b], for: song, key: key, capo: 0, lyricsOnly: true)
        XCTAssertFalse(store.hasInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertTrue(undo(store), "the cleared drawing is still there to bring back")
        XCTAssertEqual(strokes(store), 2)
        XCTAssertTrue(store.undoInk(for: song, key: "B", capo: 0, lyricsOnly: false), "each place keeps its own steps")
        store.endInkSteps()
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 2, lyricsOnly: false))
    }

    func testADrawingChangedFromElsewhereVoidsTheSteps() {
        let store = ChurchStore(directory: nil)
        draw(store, [line(1)])
        XCTAssertTrue(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        // Another device's change arrives as a plain setInk; the steps no longer describe what is stored.
        store.setInk([line(7)], for: song, key: key, capo: 0, lyricsOnly: false)
        XCTAssertFalse(store.canUndoInk(song, key: key, capo: 0, lyricsOnly: false))
        XCTAssertFalse(undo(store))
        XCTAssertEqual(strokes(store), 1)
        // The next change starts steps again from what is stored.
        draw(store, [line(7), line(8)])
        undo(store)
        XCTAssertEqual(strokes(store), 1)
    }

    func testClearRemovesEveryPageInOneStepAndUndoBringsItBackWithTheSharedSetting() {
        let store = ChurchStore(directory: nil)
        let onThisPage = line(1)
        let onAnotherPage = InkGroup(anchor: InkAnchor(section: 4, line: 0, segment: 0), drawing: line(2).drawing)
        draw(store, [onThisPage])
        draw(store, [onThisPage, onAnotherPage])
        draw(store, [onThisPage, onAnotherPage], key: "B")
        XCTAssertTrue(store.hasInk(song, key: key, capo: 0, lyricsOnly: false))
        store.clearInk(for: song, key: key, capo: 0, lyricsOnly: false)
        XCTAssertFalse(store.hasInk(song, key: key, capo: 0, lyricsOnly: false), "Clear is the drawing's every page")
        XCTAssertEqual(strokes(store, key: "B"), 2, "another key keeps its drawing")
        XCTAssertTrue(undo(store))
        XCTAssertEqual(strokes(store), 2, "one Undo brings back every mark")
        XCTAssertTrue(redo(store))
        XCTAssertFalse(store.hasInk(song, key: key, capo: 0, lyricsOnly: false))
        store.clearInk(for: song, key: key, capo: 0, lyricsOnly: false)  // nothing to clear: no step
        XCTAssertTrue(undo(store))
        XCTAssertEqual(strokes(store), 2)
    }

    /// A leader turned Share off after drawing: neither Undo nor Redo shares the drawing with the team again.
    func testUndoAndRedoKeepTheShareSettingTheLeaderLastChose() {
        let store = ChurchStore(directory: nil)
        let (a, b) = (line(1), line(2))
        func shared() -> Bool? { store.ink(song, key: key, capo: 0, lyricsOnly: false)?.shared }
        draw(store, [a])
        store.setInkShared(true, for: song, key: key, capo: 0, lyricsOnly: false, lineupSongID: "lineup-song")
        draw(store, [a, b])
        store.setInkShared(false, for: song, key: key, capo: 0, lyricsOnly: false, lineupSongID: "lineup-song")
        XCTAssertTrue(undo(store))
        XCTAssertEqual(strokes(store), 1)
        XCTAssertEqual(shared(), false, "Undo does not share what the leader made private")
        XCTAssertTrue(redo(store))
        XCTAssertEqual(strokes(store), 2)
        XCTAssertEqual(shared(), false, "nor does Redo")
    }
}
