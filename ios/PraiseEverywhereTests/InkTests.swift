import XCTest
import PencilKit
@testable import PraiseEverywhere

/// PLS-107: ink drawn on a chart stays beside the word it was drawn by, whatever the layout does, and belongs to the key it was drawn in.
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

    func testInkOfAPieceThatIsGoneMovesToTheStartOfItsSection() {
        let lost = InkAnchor(section: 0, line: 5, segment: 0)
        XCTAssertEqual(InkMath.frame(of: lost, in: frames), frames[first])
        XCTAssertNil(InkMath.frame(of: InkAnchor(section: 3, line: 0, segment: 0), in: frames))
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

    func testInkStaysOnThisDeviceAndSurvivesRestart() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ink-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let group = InkGroup(anchor: second, drawing: PKDrawing(strokes: [stroke(from: .zero, to: CGPoint(x: 5, y: 5))]).dataRepresentation())
        ChurchStore(directory: dir).setInk([group], for: "song", key: "G", capo: 1, lyricsOnly: false)
        XCTAssertEqual(ChurchStore(directory: dir).ink("song", key: "G", capo: 1, lyricsOnly: false)?.groups, [group])
        // Nothing about ink is queued for the server.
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
