// Moved from ios/README.md, where this suite was described (README line 99):
//
// chart fit and wrapping (every hymn breaks only between words, the fit's row count against the drawn chart, a set
// size stopping where every word fits its column, a word wider than its column wrapping inside it), ink drawn on the
// chart (`InkTests`: a stroke attaches to the nearest chord-and-syllable piece, keeps its place beside that piece
// when the chart is fitted again at another size, moves to the start of its section when its piece is gone, belongs
// to the key, capo and view it was drawn in, survives a relaunch with nothing queued while there is no group, and a
// section split over two columns keeps its line numbers)

import XCTest
import PencilKit
@testable import PraiseLineup

/// PLS-107: ink drawn on a chart stays beside the word it was drawn by, whatever the layout does, and belongs to the key it was drawn in.
/// How it reaches the server and the team is `SyncTests` (drawings) and `SyncLiveTests`.
@MainActor
final class InkTests: XCTestCase {
    private func stroke(from a: CGPoint, to b: CGPoint) -> PKStroke {
        let ink = PKInk(.pen, color: .black)
        let points = [PKStrokePoint(location: a, timeOffset: 0, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2),
                      PKStrokePoint(location: b, timeOffset: 0.1, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)]
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: .now))
    }

    private let first = InkAnchor(section: 0, line: 0, segment: 0)
    private let second = InkAnchor(section: 0, line: 1, segment: 2)

    private var frames: InkFrames {
        [first: CGRect(x: 20, y: 40, width: 80, height: 50), second: CGRect(x: 120, y: 100, width: 60, height: 50)]
    }

    /// Where the stroke's middle is inside a drawing, rounded.
    private func middle(_ drawing: PKDrawing) -> CGPoint {
        let b = drawing.strokes[0].renderBounds
        return CGPoint(x: b.midX.rounded(), y: b.midY.rounded())
    }

    func testAStrokeAttachesToTheNearestPiece() {
        let drawing = PKDrawing(strokes: [stroke(from: CGPoint(x: 130, y: 110), to: CGPoint(x: 150, y: 120))])
        let groups = InkMath.groups(of: drawing, frames: frames, unit: 20)
        XCTAssertEqual(groups.map(\.anchor), [second])
        let outside = PKDrawing(strokes: [stroke(from: CGPoint(x: 0, y: 30), to: CGPoint(x: 10, y: 36))])
        XCTAssertEqual(InkMath.groups(of: outside, frames: frames, unit: 20).map(\.anchor), [first])
    }

    func testInkKeepsItsPlaceBesideItsWordWhenTheChartIsFittedAgain() throws {
        let drawing = PKDrawing(strokes: [stroke(from: CGPoint(x: 130, y: 110), to: CGPoint(x: 150, y: 120))])
        let groups = InkMath.groups(of: drawing, frames: frames, unit: 20)
        // The same chart at a larger size: the piece is lower, further right and the offset grows with the text size.
        let bigger: InkFrames = [second: CGRect(x: 300, y: 400, width: 90, height: 75)]
        let moved = InkMath.compose(groups, frames: bigger, unit: 30)
        let before = middle(drawing)
        let after = middle(moved)
        XCTAssertEqual(after.x, 300 + (before.x - 120) * 1.5, accuracy: 1)
        XCTAssertEqual(after.y, 400 + (before.y - 100) * 1.5, accuracy: 1)
        // Back at the first layout the ink is where it was drawn.
        let again = InkMath.compose(groups, frames: frames, unit: 20)
        XCTAssertEqual(middle(again).x, before.x, accuracy: 1)
        XCTAssertEqual(middle(again).y, before.y, accuracy: 1)
    }

    func testInkOfAPieceThatIsGoneMovesToTheStartOfItsLineAndOtherwiseStaysHidden() {
        // The line was shortened: the ink moves to the first piece left on it.
        XCTAssertEqual(InkMath.frame(of: InkAnchor(section: 0, line: 1, segment: 7), in: frames), frames[second])
        // A line this page does not show is on another page, or gone: the ink is not drawn here and is not lost.
        XCTAssertNil(InkMath.frame(of: InkAnchor(section: 0, line: 5, segment: 0), in: frames))
        XCTAssertNil(InkMath.frame(of: InkAnchor(section: 3, line: 0, segment: 0), in: frames))
    }

    /// Review finding on PLS-108: a section the fit splits over two pages must not draw the later part's ink at the start of the
    /// earlier part, nor let a stroke on the earlier page rewrite it.
    func testInkOnTheLaterPartOfASplitSectionStaysOffTheEarlierPage() throws {
        let lines = (0..<6).map { ChartLineModel("[A]line \($0)") }
        var section = ChartSectionModel(label: "Verse 1", lines: lines)
        section.origin = 2
        let pages = ChartFitter(sections: [section], display: .identity).pages(size: 20, count: 1, in: CGSize(width: 800, height: 150))
        XCTAssertGreaterThan(pages.count, 1)
        // Each page's frames are the pieces it shows, one piece a line, standing one under the other.
        let frames: [InkFrames] = pages.map { page in
            var f: InkFrames = [:]
            for part in page.flatMap({ $0 }) {
                for i in part.lines.indices { f[InkAnchor(section: part.origin, line: part.lineOffset + i, segment: 0)] = CGRect(x: 20, y: 40 + 30 * i, width: 200, height: 24) }
            }
            return f
        }
        let lastLine = InkAnchor(section: 2, line: 5, segment: 0)
        let later = try XCTUnwrap(frames.firstIndex { $0[lastLine] != nil })
        XCTAssertGreaterThan(later, 0)
        let ink = InkGroup(anchor: lastLine, drawing: PKDrawing(strokes: [stroke(from: CGPoint(x: 2, y: 2), to: CGPoint(x: 4, y: 4))]).dataRepresentation())
        for (index, page) in frames.enumerated() where index != later {
            XCTAssertNil(InkMath.frame(of: lastLine, in: page), "page \(index + 1) drew the ink of a line it does not show")
            XCTAssertTrue(InkMath.compose([ink], frames: page, unit: 20).strokes.isEmpty)
            // A stroke drawn on this page leaves the later page's ink as it was.
            let drawn = InkGroup(anchor: try XCTUnwrap(page.keys.min { $0.line < $1.line }), drawing: Data([3]))
            XCTAssertEqual(InkMath.merge([ink], drawn: [drawn], frames: page), [ink, drawn])
        }
        XCTAssertEqual(InkMath.compose([ink], frames: frames[later], unit: 20).strokes.count, 1)
    }

    func testInkOnAnotherPageStaysWhileThisPageIsRedrawn() {
        let here = InkGroup(anchor: first, drawing: Data([1]))
        let elsewhere = InkGroup(anchor: InkAnchor(section: 4, line: 0, segment: 0), drawing: Data([2]))
        let drawn = InkGroup(anchor: first, drawing: Data([3]))
        XCTAssertEqual(InkMath.merge([here, elsewhere], drawn: [drawn], frames: frames), [elsewhere, drawn])
    }

    func testInkBelongsToTheKeyCapoAndViewItWasDrawnIn() {
        let store = ChurchStore(directory: nil)
        let group = InkGroup(anchor: first, drawing: PKDrawing(strokes: [stroke(from: .zero, to: CGPoint(x: 5, y: 5))]).dataRepresentation())
        store.setInk([group], for: "song", key: "A", capo: 0, lyricsOnly: false)
        XCTAssertEqual(store.ink("song", key: "A", capo: 0, lyricsOnly: false)?.groups, [group])
        XCTAssertNil(store.ink("song", key: "B", capo: 0, lyricsOnly: false))
        XCTAssertNil(store.ink("song", key: "A", capo: 2, lyricsOnly: false))
        XCTAssertNil(store.ink("song", key: "A", capo: 0, lyricsOnly: true))
        // The badge offers the way back to the key the ink is in, and only from another key.
        XCTAssertEqual(store.otherInk("song", key: "B", capo: 0, lyricsOnly: false)?.key, "A")
        XCTAssertNil(store.otherInk("song", key: "A", capo: 0, lyricsOnly: false))
        store.setInk([], for: "song", key: "A", capo: 0, lyricsOnly: false)
        XCTAssertNil(store.otherInk("song", key: "B", capo: 0, lyricsOnly: false))
    }

    /// Without a group nothing is queued for the server: the drawing is kept here across a relaunch alone (with a group it goes as a song note, `SyncTests`).
    func testInkSurvivesARestartAndWithoutAGroupNothingIsQueued() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ink-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let group = InkGroup(anchor: second, drawing: PKDrawing(strokes: [stroke(from: .zero, to: CGPoint(x: 5, y: 5))]).dataRepresentation())
        ChurchStore(directory: dir).setInk([group], for: "song", key: "G", capo: 1, lyricsOnly: false)
        XCTAssertEqual(ChurchStore(directory: dir).ink("song", key: "G", capo: 1, lyricsOnly: false)?.groups, [group])
        // Nothing about ink is queued for the server without a group.
        let store = ChurchStore(directory: dir)
        var queued = false
        store.onOutboxChange = { queued = true }
        store.setInk([group], for: "song2", key: "G", capo: 1, lyricsOnly: false)
        XCTAssertFalse(queued)
    }

    func testASectionSplitOverColumnsKeepsItsLineNumbers() {
        let lines = (0..<6).map { ChartLineModel("[A]line \($0)") }
        var section = ChartSectionModel(label: "Verse 1", lines: lines)
        section.origin = 2
        let fitter = ChartFitter(sections: [section], display: .identity)
        let pages = fitter.pages(size: 20, count: 2, in: CGSize(width: 800, height: 150))
        let parts = pages.flatMap { $0 }.flatMap { $0 }
        XCTAssertGreaterThan(parts.count, 1)
        XCTAssertTrue(parts.allSatisfy { $0.origin == 2 })
        var next = 0
        for part in parts { XCTAssertEqual(part.lineOffset, next); next += part.lines.count }
        XCTAssertEqual(next, 6)
    }
}
