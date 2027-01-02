// ink drawn on the real chart (`InkFollowsWordTests`: a line drawn just under any word stays under that word in every other layout of the chart
// - text size, columns, width, lyrics only, edit mode and the iPhone's own text size; a mark on a chord and a chord written by hand over a word
// stay with theirs; a mark on a bar stays with its bar where the row of bars wraps; the chart reports each word where its letters are drawn)

import PencilKit
import SwiftUI
import UIKit
import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 6.1): "Ink sticks to the chord or word it was drawn over, so it follows its word when the text size, columns, Fit or screen change
/// the layout." A line under "Early" on the song page stood under "shall" in stage mode: on a wrapped line the chart reported its chords alone,
/// so a line under a word went to the chord of the row below, and a word stayed with its chord wherever its own row went.
@MainActor
final class InkFollowsWordTests: XCTestCase {
    /// The kinds of line a chart holds: words before the first chord, chords inside a word, two chords on one word, a chord wider than the words
    /// under it, a chord after the last word, a line with no chord, a row of bars, a note after the line, and a word wider than a narrow column.
    private static let sections = [
        ChartSectionModel(
            label: "Verse 1",
            lines: [
                ChartLineModel("[D]Holy, holy, [Bm]ho[A]ly! [G]Lord God Al[D]mighty!", note: "softly here"),
                ChartLineModel("Early in the [A]morning our [D]song shall rise to [A]Thee;"),
                ChartLineModel("[Ebmaj7/G]O a [F#m7b5]to be [G][C]near, Lord, to [A]Thee [D]"),
                ChartLineModel("[D] / / / | [G] / / / | [A] / / / | [D] / / / | x2"),
                ChartLineModel("Casting down their golden crowns around the glassy sea"),
            ]),
        ChartSectionModel(
            label: "Chorus",
            lines: [
                ChartLineModel("[G]Hallelujah, unsearchable[D]ness of His everlasting [A7]kindness"),
                ChartLineModel("[D]Early in the [A]morning our [E7]song shall rise to"),
            ]),
    ].anchoredToChart

    private struct Layout: Hashable, CustomStringConvertible {
        var name: String
        var size: CGFloat
        var columns = 1
        var width: CGFloat = 370
        var typeSize = DynamicTypeSize.large
        var editing = false
        var description: String { name }
    }

    private static let layouts = [
        Layout(name: "the song page", size: 18),
        Layout(name: "smaller text", size: 14),
        Layout(name: "larger text", size: 25),
        Layout(name: "stage mode's two columns", size: 24, columns: 2),
        Layout(name: "an iPad's three columns", size: 18, columns: 3, width: 1_000),
        Layout(name: "a wide page", size: 21, width: 1_100),
        Layout(name: "the iPhone's largest text", size: 18, typeSize: .accessibility5),
        Layout(name: "edit mode", size: 18, editing: true),
    ]

    /// The chart as it stands in one layout.
    private struct Page {
        var frames: InkFrames = [:]
        var words = InkWords()
        var size: CGFloat = 0
        var image: UIImage?

        /// The words with letters, in order, each with the part of its room its letters take, from its capitals to the gap under it.
        var lettered: [(place: InkPlace, letters: CGRect)] = []
    }

    private final class Reported {
        var chart: (InkFrames, InkWords)?
        func keep(_ frames: InkFrames, _ words: InkWords) -> Color {
            chart = (frames, words)
            return .clear
        }
    }

    private struct Reader<Content: View>: View {
        let reported: Reported
        let content: Content
        var body: some View {
            content.overlayPreferenceValue(InkFramesKey.self) { chart in
                GeometryReader { geo in reported.keep(chart.pieces(in: geo), chart.words(in: geo)) }
            }
        }
    }

    private var pages: [String: Page] = [:]

    private func page(_ layout: Layout, lyricsOnly: Bool = false, photographed: Bool = false) -> Page {
        let key = "\(layout.name) \(lyricsOnly) \(photographed)"
        if let page = pages[key] { return page }
        let traits = UITraitCollection {
            $0.preferredContentSizeCategory = layout.typeSize.uiCategory
            $0.displayScale = 3
        }
        let fitter = ChartFitter(sections: Self.sections, display: .identity, lyricsOnly: lyricsOnly, traits: traits, displayScale: 3)
        let area = CGSize(width: layout.width, height: 4_000)
        let width = fitter.columnWidth(layout.size, count: layout.columns, in: area)
        let editing = layout.editing ? ChartEditing(onChord: { _ in }, onWord: { _ in }) : nil
        let chart = PLChordChart(
            sections: Self.sections, lyricsOnly: lyricsOnly, size: layout.size, columns: layout.columns,
            plan: layout.editing ? nil : fitter.plan(of: Self.sections, size: layout.size, width: width), reportsInkFrames: true, editing: editing)
        let reported = Reported()
        let host = UIHostingController(
            rootView: Reader(reported: reported, content: chart.environment(\.dynamicTypeSize, layout.typeSize)).environment(\.displayScale, 3)
                .ignoresSafeArea())
        let height = host.sizeThatFits(in: CGSize(width: layout.width, height: .greatestFiniteMagnitude)).height
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: layout.width, height: height))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        let end = Date().addingTimeInterval(5)
        while reported.chart?.0.isEmpty != false, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        var page = Page(size: layout.size)
        (page.frames, page.words) = reported.chart ?? ([:], InkWords())
        if photographed {
            page.image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { host.view.layer.render(in: $0.cgContext) }
        }
        window.isHidden = true
        let letters = page.words.letters
        let font = UIFont(name: "Figtree-Regular", size: letters) ?? .systemFont(ofSize: letters)
        for (s, section) in Self.sections.enumerated() {
            for (l, line) in section.lines.enumerated() where BarRow(line, beatsPerBar: 4) == nil {
                for piece in line.pieces(showingChords: !lyricsOnly) where !piece.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    let place = InkPlace(anchor: InkAnchor(section: s, line: l, segment: piece.segment), word: piece.word)
                    guard let room = page.words.frames[place]?.room else {
                        XCTFail("\(layout) reports no place for \"\(piece.text)\" of line \(l + 1) of section \(s + 1)")
                        continue
                    }
                    // The last word of a piece has the room to the piece's end, which a wide chord puts far past the word.
                    let word = piece.text.trimmingCharacters(in: .whitespaces) as NSString
                    let wide = min(room.width, word.size(withAttributes: [.font: font]).width)
                    page.lettered.append((place, CGRect(x: room.minX, y: room.maxY - 0.95 * letters, width: wide, height: 0.95 * letters)))
                }
            }
        }
        pages[key] = page
        return page
    }

    /// A pen's line from `a` to `b`. `number` tells it from every other line of its drawing, in whatever order they come back.
    private func line(_ number: Int, from a: CGPoint, to b: CGPoint) -> PKStroke {
        let points = [a, b].enumerated().map {
            PKStrokePoint(
                location: $1, timeOffset: Double($0) * 0.1, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(
            ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: Double(number))))
    }

    private func number(_ stroke: PKStroke) -> Int { Int(stroke.path.creationDate.timeIntervalSinceReferenceDate.rounded()) }

    /// Where the words' baseline and the capitals of a row below are, in letter sizes from the bottom of a word's row.
    private static let gap: ClosedRange<CGFloat> = -0.25...0.25
    private static let depths: [CGFloat] = [-0.2, -0.1, 0, 0.1, 0.2]

    /// Every word, each with a line under it at every depth of the gap, drawn in every layout a person can draw in and shown in every other.
    /// A page's lines are one drawing, as a person's are: PencilKit notes every drawing an app makes or reads in the app's settings, and a
    /// drawing for every depth put more in them than the 4 MB they may hold.
    private func check(lyricsOnly: Bool, file: StaticString = #filePath, test: UInt = #line) -> (lines: Int, moved: [String]) {
        var lines = 0
        var moved: [String] = []
        for from in Self.layouts where !from.editing {
            let drawn = page(from, lyricsOnly: lyricsOnly)
            let under = drawn.lettered.indices.flatMap { word in Self.depths.map { (word: word, depth: $0) } }
            let strokes = under.enumerated().map { i, line in
                let letters = drawn.lettered[line.word].letters
                let y = letters.maxY + line.depth * drawn.words.letters
                return self.line(i, from: CGPoint(x: letters.minX + 1, y: y), to: CGPoint(x: letters.maxX - 1, y: y))
            }
            let groups = InkMath.groups(of: PKDrawing(strokes: strokes), frames: drawn.frames, words: drawn.words, unit: drawn.size)
            for to in Self.layouts {
                let shown = page(to, lyricsOnly: lyricsOnly)
                let now = InkMath.compose(groups, frames: shown.frames, words: shown.words, unit: shown.size).strokes
                XCTAssertEqual(now.count, strokes.count, "\(from) to \(to) lost lines", file: file, line: test)
                for stroke in now {
                    let line = under[number(stroke)]
                    let word = shown.lettered[line.word]
                    let middle = CGPoint(x: stroke.renderBounds.midX, y: stroke.renderBounds.midY)
                    let below = (middle.y - word.letters.maxY) / shown.words.letters
                    lines += 1
                    if !(word.letters.minX...word.letters.maxX).contains(middle.x) || !Self.gap.contains(below) {
                        moved.append("\(from) to \(to): the line \(line.depth) under \(word.place) is now at \(middle), the word at \(word.letters)")
                    }
                }
            }
        }
        return (lines, moved)
    }

    func testALineJustUnderAWordStaysUnderItInEveryLayout() {
        for lyricsOnly in [false, true] {
            let (lines, moved) = check(lyricsOnly: lyricsOnly)
            XCTAssertGreaterThan(lines, 10_000, "too few lines were looked at")
            XCTAssertTrue(moved.isEmpty, "\(moved.count) of \(lines) lines left their word, such as \(moved.prefix(5).joined(separator: "\n"))")
            print("InkFollowsWord: \(lines) lines under \(page(Self.layouts[0], lyricsOnly: lyricsOnly).lettered.count) words, lyrics only \(lyricsOnly)")
        }
    }

    /// A word's place comes from the fit's measure of its text, so it is held against the picture: in the row of its letters, a word's drawing
    /// starts where its place does, ends where its last letter does, and the space after it, up to the next word's place, is empty.
    func testTheChartReportsEachWordWhereItsLettersAreDrawn() throws {
        for layout in Self.layouts {
            let page = page(layout, lyricsOnly: true, photographed: true)
            let image = try XCTUnwrap(page.image?.cgImage)
            let scale = CGFloat(image.width) / layout.width
            let pixels = try XCTUnwrap(Pixels(image))
            let size = page.words.letters
            for (place, letters) in page.lettered {
                let room = try XCTUnwrap(page.words.frames[place]?.room)
                let row = Int((letters.minY * scale).rounded(.up))...Int((room.maxY - 0.26 * size) * scale)
                let edge = 0.05 * size
                let drawn = (Int((room.minX + edge) * scale)...Int((room.maxX - edge) * scale)).filter { pixels.isInked(x: $0, rows: row) }
                let first = CGFloat(try XCTUnwrap(drawn.first, "\(layout): nothing is drawn at \(place)")) / scale
                XCTAssertLessThan(first, room.minX + 0.2 * size, "\(layout): \(place) starts after its place")
                if letters.maxX < room.maxX - 2 * edge {
                    let last = CGFloat(try XCTUnwrap(drawn.last)) / scale
                    XCTAssertEqual(last, letters.maxX, accuracy: 0.2 * size, "\(layout): \(place) ends elsewhere than its letters")
                }
            }
        }
    }

    /// A chord's middle and the first stroke of a chord written over a word are not on the word, and go with it all the same: the ring round
    /// every chord is round that chord in every layout, and the hand-written chord is in one piece over its word.
    func testAMarkOnAChordAndAChordWrittenOverAWordStayWithTheirs() throws {
        for from in Self.layouts where !from.editing {
            let drawn = page(from)
            let chords = drawn.words.frames.filter { $0.value.chordWidth > 0 }.sorted { $0.key.order < $1.key.order }
            XCTAssertGreaterThan(chords.count, 15)
            /// The middle of a word's chord: half its width across, without the gap after it, and half its capitals up.
            func middle(_ page: Page, _ place: InkPlace, width: CGFloat) throws -> CGPoint {
                let room = try XCTUnwrap(page.words.frames[place]?.room)
                return CGPoint(x: room.minX + width / 2, y: room.maxY - 1.75 * page.words.letters)
            }
            let widths = chords.map { ($0.value.chordWidth - 0.35 * drawn.size) / drawn.words.letters }
            let marks = try zip(chords, widths).enumerated().map { i, chord in
                let at = try middle(drawn, chord.0.key, width: chord.1 * drawn.words.letters)
                return line(i, from: CGPoint(x: at.x - 4, y: at.y), to: CGPoint(x: at.x + 4, y: at.y))
            }
            let groups = InkMath.groups(of: PKDrawing(strokes: marks), frames: drawn.frames, words: drawn.words, unit: drawn.size)
            // "Early in the": a chord of three strokes written over "in", which has none, and reaching over "the".
            let over = InkPlace(anchor: InkAnchor(section: 1, line: 1, segment: 0), word: 1)
            let word = try XCTUnwrap(drawn.words.frames[over]?.room)
            let pen = drawn.words.letters
            let written = (0..<3).map { i in
                let x = word.minX + CGFloat(i) * 0.5 * pen
                return line(i, from: CGPoint(x: x, y: word.maxY - 1.9 * pen), to: CGPoint(x: x + 0.3 * pen, y: word.maxY - 1.2 * pen))
            }
            let hand = InkMath.groups(of: PKDrawing(strokes: written), frames: drawn.frames, words: drawn.words, unit: drawn.size)
            XCTAssertEqual(hand.count, 1, "\(from): a chord written by hand came apart")
            for to in Self.layouts {
                let shown = page(to)
                for stroke in InkMath.compose(groups, frames: shown.frames, words: shown.words, unit: shown.size).strokes {
                    let i = number(stroke)
                    let at = try middle(shown, chords[i].key, width: widths[i] * shown.words.letters)
                    let off = CGPoint(x: stroke.renderBounds.midX - at.x, y: stroke.renderBounds.midY - at.y)
                    XCTAssertLessThan(hypot(off.x, off.y), 0.25 * shown.words.letters, "\(from) to \(to): the mark left the chord at \(chords[i].key)")
                }
                let room = try XCTUnwrap(shown.words.frames[over]?.room)
                let chord = try XCTUnwrap(InkMath.compose(hand, frames: shown.frames, words: shown.words, unit: shown.size).strokes.first)
                XCTAssertEqual(chord.renderBounds.midX, room.minX + 0.15 * shown.words.letters, accuracy: 0.1 * shown.words.letters, "\(from) to \(to)")
                XCTAssertEqual(chord.renderBounds.midY, room.maxY - 1.55 * shown.words.letters, accuracy: 0.1 * shown.words.letters, "\(from) to \(to)")
            }
        }
    }

    /// A narrower layout wraps a row of bars between bars: a line under a chord, one under a bar's box and one beside the row stay with their bar.
    func testAMarkOnABarStaysWithItsBarWhereTheRowWraps() throws {
        let row = InkAnchor(section: 0, line: 3, segment: 0)
        // Four bars and the "x2" beside them.
        let bars = (0...4).map { InkPlace(anchor: row, word: $0) }
        /// How far down a bar's box each line goes, in box heights; the last is in the gap under it.
        let barDepths: [CGFloat] = [0.5, 0.9, 1.05]
        func boxes(_ page: Page) throws -> [CGRect] {
            try bars.map { try XCTUnwrap(page.words.frames[$0]?.room, "no place for bar \(($0.word ?? 0) + 1)") }
        }
        var rows: Set<Int> = []
        for from in Self.layouts where !from.editing {
            let drawn = page(from)
            let under = try boxes(drawn)
            rows.insert(Set(under.prefix(4).map(\.minY)).count)
            let marks = under.indices.flatMap { bar in barDepths.indices.map { (bar: bar, depth: $0) } }
            let strokes = marks.enumerated().map { i, mark in
                let box = under[mark.bar]
                let y = box.minY + barDepths[mark.depth] * box.height
                return line(i, from: CGPoint(x: box.minX + 3, y: y), to: CGPoint(x: box.maxX - 3, y: y))
            }
            let groups = InkMath.groups(of: PKDrawing(strokes: strokes), frames: drawn.frames, words: drawn.words, unit: drawn.size)
            for to in Self.layouts {
                let shown = page(to)
                let now = InkMath.compose(groups, frames: shown.frames, words: shown.words, unit: shown.size).strokes
                XCTAssertEqual(now.count, strokes.count, "\(from) to \(to) lost lines")
                let boxes = try boxes(shown)
                for stroke in now {
                    let mark = marks[number(stroke)]
                    let box = boxes[mark.bar]
                    let across = (stroke.renderBounds.midX - box.minX) / box.width
                    let down = (stroke.renderBounds.midY - box.minY) / box.height
                    XCTAssertEqual(across, 0.5, accuracy: 0.15, "\(from) to \(to): the line left bar \(mark.bar + 1)")
                    XCTAssertEqual(down, barDepths[mark.depth], accuracy: 0.15, "\(from) to \(to): the line left bar \(mark.bar + 1)")
                }
            }
        }
        XCTAssertTrue(rows.contains(1) && rows.count > 1, "the layouts drawn in have to hold the row whole and wrapped, not \(rows) rows")
    }

    /// A picture's pixels: which columns have anything drawn in them.
    private struct Pixels {
        private let bytes: [UInt8]
        private let width: Int, height: Int

        init?(_ image: CGImage) {
            let (width, height) = (image.width, image.height)
            var bytes = [UInt8](repeating: 255, count: width * height)
            let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard
                    let context = CGContext(
                        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)
                else { return false }
                context.setFillColor(gray: 1, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { return nil }
            (self.bytes, self.width, self.height) = (bytes, width, height)
        }

        func isInked(x: Int, rows: ClosedRange<Int>) -> Bool {
            guard (0..<width).contains(x) else { return false }
            return rows.clamped(to: 0...(height - 1)).contains { bytes[$0 * width + x] < 128 }
        }
    }
}
