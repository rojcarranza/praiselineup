import ChordKit
import SwiftUI

// MARK: Chord chart layouts

/// The chart's columns side by side, tops level, each an equal share of the width: the width ChartFitter fits a column to. Each column is
/// laid out at its share only. A row of flexible columns in an HStack is first measured at no width and at unlimited width, and at no width
/// every line too long for one row lays out each word and chord a letter wide, which SwiftUI keeps: on an iPhone in stage mode a page of such
/// lines held 8 MB more than the same page in one column.
struct PLChartColumnsLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width.isFinite else {
            // No width to share: each column at its own width, as a row of them would be.
            let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)) }
            return CGSize(width: sizes.reduce(0) { $0 + $1.width } + gaps(subviews.count), height: sizes.map(\.height).max() ?? 0)
        }
        let share = columnWidth(width, count: subviews.count)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: share, height: proposal.height)).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let share = columnWidth(bounds.width, count: subviews.count)
        for (i, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(i) * (share + spacing), y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: share, height: proposal.height))
        }
    }

    private func gaps(_ count: Int) -> CGFloat { spacing * CGFloat(max(count - 1, 0)) }

    private func columnWidth(_ width: CGFloat, count: Int) -> CGFloat { max((width - gaps(count)) / CGFloat(max(count, 1)), 0) }
}

/// Wraps its children onto new lines. The children of each line stand by `alignment`, as an HStack of that alignment stands its own.
struct PLFlowLayout: Layout {
    var alignment: VerticalAlignment = .bottom
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 0
    /// Each line centred under the widest, rather than starting at the left edge.
    var centersLines = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (i, frame) in result.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        /// How far below its top each child has the alignment's guide. The guides of a line stand level.
        var guides: [CGFloat] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var aboveGuide: CGFloat = 0
        var belowGuide: CGFloat = 0
        var maxW: CGFloat = 0
        var rowStart = 0
        var rows: [Range<Int>] = []
        func closeRow() {
            for i in rowStart..<frames.count { frames[i].origin.y = y + aboveGuide - guides[i] }
            y += aboveGuide + belowGuide
            rows.append(rowStart..<frames.count)
            rowStart = frames.count
        }
        for s in subviews {
            var sz = s.dimensions(in: .unspecified)
            // A child wider than the line takes the line's width and wraps, so it cannot push the page past the screen (PREB-49). A chart syllable is fixed and keeps its own.
            if sz.width > width { sz = s.dimensions(in: ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + sz.width > width + 0.5 {
                closeRow()
                y += lineSpacing
                x = 0
                aboveGuide = 0
                belowGuide = 0
            }
            frames.append(CGRect(x: x, y: 0, width: sz.width, height: sz.height))
            guides.append(sz[alignment])
            x += sz.width + spacing
            aboveGuide = max(aboveGuide, sz[alignment])
            belowGuide = max(belowGuide, sz.height - sz[alignment])
            maxW = max(maxW, x - spacing)
        }
        closeRow()
        if centersLines {
            for row in rows where !row.isEmpty {
                let inset = (maxW - frames[row.upperBound - 1].maxX) / 2
                for i in row { frames[i].origin.x += inset }
            }
        }
        return (CGSize(width: maxW, height: y), frames)
    }
}

/// Where the pieces of a chart line go when it needs more than one row (PREB-43). A row breaks between words; a word goes to the
/// next row whole, and breaks at a chord mark only when it is wider than a row. The chart and ChartFitter both place lines here, so
/// the fit measures the rows the chart draws.
enum ChartLineWrap {
    struct Item {
        var width: CGFloat
        /// 0 for no chord.
        var chordWidth: CGFloat = 0
        var startsWord = true
        /// The width of the hyphen that joins this piece to the syllable before it where a chord leaves a gap between them (SplitWord);
        /// 0 where no hyphen can join them.
        var hyphen: CGFloat = 0
        /// A chord over nothing inside a word (spir[C][G]it): the gap of the hyphen after it starts at the syllable before it.
        var blank = false
    }

    struct Placement: Equatable {
        var row: Int
        var x: CGFloat
        /// Where the gap a hyphen stands in starts, the end of the syllable before; the gap ends at `x`. nil where no hyphen stands.
        var hyphenFrom: CGFloat?
    }

    private struct Row {
        var x: CGFloat = 0, chordEnd: CGFloat = 0
        /// Where the words of the row's last piece with words end, nil before the first: a hyphen's gap starts there.
        var wordsEnd: CGFloat?
        var isEmpty: Bool { x == 0 && chordEnd == 0 }
        var right: CGFloat { max(x, chordEnd) }

        /// Takes in an item and returns where it starts. Words run on under a chord wider than its own word, as they do in one segment;
        /// only the next chord has to clear it. A syllable that clears it inside a word stands past the hyphen's room.
        @discardableResult mutating func take(_ item: Item) -> (start: CGFloat, hyphenFrom: CGFloat?) {
            var start = item.chordWidth > 0 ? max(x, chordEnd) : x
            var hyphenFrom: CGFloat?
            if let from = wordsEnd, let room = SplitWord.hyphenRoom(gap: start - from, hyphen: item.hyphen) {
                hyphenFrom = from
                start = from + room
            }
            x = start + item.width
            if item.chordWidth > 0 { chordEnd = start + item.chordWidth }
            if !item.blank { wordsEnd = x }
            return (start, hyphenFrom)
        }

        func right(after items: some Sequence<Item>) -> CGFloat {
            var row = self
            for item in items { row.take(item) }
            return row.right
        }
    }

    private static func words(_ items: [Item]) -> [ArraySlice<Item>] {
        var words: [ArraySlice<Item>] = []
        var start = items.startIndex
        for i in items.indices.dropFirst() where items[i].startsWord {
            words.append(items[start..<i])
            start = i
        }
        if start < items.endIndex { words.append(items[start...]) }
        return words
    }

    static func place(_ items: [Item], in width: CGFloat) -> [Placement] {
        var placed: [Placement] = []
        var row = 0
        var current = Row()
        for word in words(items) {
            if !current.isEmpty, current.right(after: word) > width {
                row += 1
                current = Row()
            }
            for item in word {
                if !current.isEmpty, current.right(after: CollectionOfOne(item)) > width {
                    row += 1
                    current = Row()
                }
                let taken = current.take(item)
                placed.append(Placement(row: row, x: taken.start, hyphenFrom: taken.hyphenFrom))
            }
        }
        return placed
    }

    /// Whether every word fits a row of its own.
    static func keepsWordsWhole(_ items: [Item], in width: CGFloat) -> Bool {
        words(items).allSatisfy { Row().right(after: $0) <= width }
    }
}

/// Draws a chart line that needs more than one row, in the rows ChartLineWrap gives it. Its subviews are each piece's chord, when the
/// piece has one, then the hyphen joining it to the syllable before, where `joins` says so, then its lyric, and last the line's note if
/// it shows one. Chord and lyric are separate subviews so a chord can stand wider than its word without pushing the next word away. A row
/// with no chord leaves out the chord row. A hyphen no gap needs is given no room, which hides it.
struct PLChartLineLayout: Layout {
    var pieces: [ChartLinePiece]
    /// For each piece, whether a hyphen subview stands before its lyric (SplitWord.joins).
    var joins: [Bool]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arranged = arrange(width: bounds.width, subviews: subviews)
        for (i, frame) in arranged.frames.enumerated() {
            // A word may grow upward by its reach, to its row's top, which a view of a natural size ignores.
            subviews[i].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.maxY), anchor: .bottomLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height + arranged.reach[i]))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect], reach: [CGFloat]) {
        // A piece wider than the row takes the row's width and wraps, so it cannot push the page past the screen (PREB-55).
        let sizes = subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            return size.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size
        }
        var items: [ChartLineWrap.Item] = []
        var parts: [(chord: Int?, hyphen: Int?, lyric: Int)] = []
        var next = 0
        for (index, piece) in pieces.enumerated() {
            let chord = piece.chord == nil ? nil : next
            if chord != nil { next += 1 }
            let hyphen = joins[index] ? next : nil
            if hyphen != nil { next += 1 }
            items.append(
                ChartLineWrap.Item(
                    width: sizes[next].width, chordWidth: chord.map { sizes[$0].width } ?? 0, startsWord: piece.startsWord,
                    hyphen: hyphen.map { sizes[$0].width } ?? 0, blank: piece.text.isEmpty))
            parts.append((chord, hyphen, next))
            next += 1
        }
        if next < sizes.count {
            items.append(ChartLineWrap.Item(width: sizes[next].width))
            parts.append((nil, nil, next))
        }
        let placed = ChartLineWrap.place(items, in: width)
        var frames = [CGRect](repeating: .zero, count: sizes.count)
        var reach = [CGFloat](repeating: 0, count: sizes.count)
        var y: CGFloat = 0
        var maxWidth: CGFloat = 0
        var start = 0
        while start < placed.count {
            let row = start..<(placed[start...].firstIndex { $0.row != placed[start].row } ?? placed.count)
            let chordHeight = row.compactMap { parts[$0].chord.map { sizes[$0].height } }.max() ?? 0
            let lyricHeight = row.map { sizes[parts[$0].lyric].height }.max() ?? 0
            for i in row {
                let x = placed[i].x
                let lyric = parts[i].lyric
                frames[lyric] = CGRect(origin: CGPoint(x: x, y: y + chordHeight + lyricHeight - sizes[lyric].height), size: sizes[lyric])
                reach[lyric] = chordHeight + lyricHeight - sizes[lyric].height
                maxWidth = max(maxWidth, x + sizes[lyric].width)
                if let chord = parts[i].chord {
                    frames[chord] = CGRect(origin: CGPoint(x: x, y: y + chordHeight - sizes[chord].height), size: sizes[chord])
                    maxWidth = max(maxWidth, x + sizes[chord].width)
                }
                if let hyphen = parts[i].hyphen {
                    // On the lyrics' bottom edge, as tall as a lyric of its font, so it stands on their baseline.
                    let bottom = y + chordHeight + lyricHeight
                    if let from = placed[i].hyphenFrom {
                        frames[hyphen] = CGRect(x: from, y: bottom - sizes[hyphen].height, width: x - from, height: sizes[hyphen].height)
                    } else {
                        frames[hyphen] = CGRect(x: x, y: bottom, width: 0, height: 0)
                    }
                }
            }
            y += chordHeight + lyricHeight
            start = row.upperBound
        }
        return (CGSize(width: maxWidth, height: y), frames, reach)
    }
}

/// A word a chord splits (issue #1124). Where a chord inside a word is wider than its syllable, the rest of the word stands past the chord,
/// and the bare gap read as two words ("A    lone"). A hyphen stands in the middle of such a gap, as a hymnal prints a word sung over two
/// notes. The chart draws it in both drawings of a line and ChartFitter measures the same room. Lengths are in widths of the lyrics' own
/// hyphen, so they follow the text size and Dynamic Type as the letters do.
enum SplitWord {
    /// A narrower gap, about half of the lyrics' word space, still reads as one word and gets no hyphen.
    static let least: CGFloat = 0.3
    /// The least room a hyphen stands in: itself and a quarter of itself each side, so it never touches a letter.
    static let room: CGFloat = 1.5

    /// Whether a hyphen may join two parts of the line: a letter or digit ends the first and starts the second. A chord before punctuation
    /// ("Lord[G]'s") or after a hyphen the words already have ("long-[G]suffering") leaves no word to join.
    static func joins(_ before: String, _ after: String) -> Bool {
        guard let last = before.last, let first = after.first else { return false }
        return (last.isLetter || last.isNumber) && (first.isLetter || first.isNumber)
    }

    /// For each part of a line, the part with the rest of its word when a hyphen joins the two: the next part with words, past chords
    /// that stand over nothing between them (spir[C][G]it, issue #1143), whose gap the one hyphen spans. nil where no hyphen follows.
    static func nextSyllable(_ texts: [String]) -> [Int?] {
        texts.indices.map { i in
            guard let next = texts[(i + 1)...].firstIndex(where: { !$0.isEmpty }) else { return nil }
            return joins(texts[i], texts[next]) ? next : nil
        }
    }

    /// For each piece of a line, whether a hyphen may join it to the syllable before: both are parts of one word.
    static func joins(_ pieces: [ChartLinePiece]) -> [Bool] {
        let joined = Set(nextSyllable(pieces.map(\.text)).compactMap { $0 })
        return pieces.indices.map(joined.contains)
    }

    /// The parts of a line in the order they stand, from where `next` (nextSyllable) leads: a part alone, or a syllable with the chords
    /// over nothing after it, up to the rest of its word.
    static func runs(_ next: [Int?]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var start = 0
        while start < next.count {
            let end = next[start] ?? start + 1
            runs.append(start..<end)
            start = end
        }
        return runs
    }

    /// The room between a syllable and the rest of its word when a hyphen stands in it: `gap` widened to hold the hyphen. nil where no
    /// hyphen stands, because nothing joins the two (`hyphen` 0) or the gap is too narrow to part them.
    static func hyphenRoom(gap: CGFloat, hyphen: CGFloat) -> CGFloat? {
        guard hyphen > 0, gap >= hyphen * least else { return nil }
        return max(gap, hyphen * room)
    }
}

// MARK: Chart plan

/// One credit line broken into rows: every row `rowHeight` tall and standing `pitch` below the one above, the last row taking its own height.
struct ChartCreditPlan: Equatable {
    var text: String
    var rows: [String]
    var rowHeight: CGFloat
    var pitch: CGFloat

    var height: CGFloat { rowHeight + pitch * CGFloat(rows.count - 1) }
}

/// What the fit decided about a chart at one text size in columns of one width: where every piece of every line stands and how tall every
/// line, heading and credit block is. The chart (`PLChordChart`) draws exactly this and decides nothing: each piece is placed at its planned
/// spot at its own size, and each line, heading and the credits take their planned height, so a measuring error is a pixel of overlap, never
/// an extra row.
struct ChartPlan: Equatable {
    /// Every line of words, by its content: a line is planned by its text, size and the column's width only.
    var lines: [ChartLineModel: ChartLinePlan] = [:]
    /// Every section's heading blocks, by the section less its lines (`headingKey`).
    var headings: [ChartSectionModel: ChartHeadingPlan] = [:]
    /// The credits under the last column, and the room they take there.
    var creditsHeight: CGFloat = 0
    /// Each credit as the rows the fit broke it into: the chart draws one fixed-size Text a row, so SwiftUI's own rounding of a wrapped credit's
    /// row spacing cannot change the credits' height.
    var credits: [ChartCreditPlan] = []
    /// What the plan was made for. A plan stands for the words, chords and notes it was made with: the chart draws it only while they are still
    /// the chart's own, because a line's pieces number differently once Lyrics only, Notes or the time signature change.
    var inputs: Inputs?

    struct Inputs: Equatable {
        var lyricsOnly: Bool
        var showNotes: Bool
        var beatsPerBar: Int
        var display: ChordDisplay
        var size: CGFloat
    }

    /// A section as its heading plan is keyed: nothing of its lines or of where it stands.
    static func headingKey(_ section: ChartSectionModel) -> ChartSectionModel {
        var key = section
        key.lines = []
        key.origin = 0
        key.lineOffset = 0
        return key
    }

    /// The height a column of sections is drawn, `gap` apart.
    func columnHeight(_ column: [ChartSectionModel], gap: CGFloat, lineGap: CGFloat) -> CGFloat {
        column.enumerated().reduce(0) { $0 + ($1.offset > 0 ? gap : 0) + sectionHeight($1.element, lineGap: lineGap) }
    }

    func sectionHeight(_ section: ChartSectionModel, lineGap: CGFloat) -> CGFloat {
        Self.sectionHeight(
            heading: headings[Self.headingKey(section)] ?? ChartHeadingPlan(), lines: section.repeatOf == nil ? section.lines.compactMap { lines[$0] } : [],
            isRepeat: section.repeatOf != nil, lineGap: lineGap)
    }

    /// A section's height: its heading blocks, then a repeat's sign or its lines, `lineGap` apart. The chart draws no line a lyrics-only chart hides.
    static func sectionHeight(heading: ChartHeadingPlan, lines: [ChartLinePlan], isRepeat: Bool, lineGap: CGFloat) -> CGFloat {
        var height = heading.header?.height ?? 0
        if isRepeat { return height + (height > 0 ? lineGap : 0) + (heading.again?.height ?? 0) }
        for line in lines where !line.isHidden { height += (height > 0 ? lineGap : 0) + line.height }
        return height
    }
}

/// A heading block of a section: whether its second part stands under its first, and the height the block is drawn.
struct ChartHeadingBlock: Equatable {
    var stacked: Bool
    var height: CGFloat
}

/// The blocks above a section's lines: the name with its note, or the carried-on name, and a repeat's sign.
struct ChartHeadingPlan: Equatable {
    var header: ChartHeadingBlock?
    var again: ChartHeadingBlock?
}

/// One line of a chart as planned: its pieces' frames in the line's own space, its note's frame and its height.
struct ChartLinePlan: Equatable {
    enum Kind: Equatable {
        /// On one row, every segment whole under its chord (`items` index the line's segments).
        case wholeSegments
        /// Word by word on the rows `ChartLineWrap` gives (`items` index `ChartLineModel.pieces`).
        case wordByWord
        case barRow
    }

    struct Item: Equatable {
        var index: Int
        /// The piece with its chord's row over it, at the bottom of its row.
        var frame: CGRect
        var chordHeight: CGFloat
        /// A word wider than its row wraps inside its frame, which is as tall as its rows.
        var wraps = false
        /// A chord wider than its row wraps inside the frame too, as tall as its lines (`chordHeight`).
        var chordWraps = false
        /// Where the hyphen standing in the gap before this piece, or after its syllable, goes.
        var hyphen: CGRect?
        /// Where each word of the piece starts across its frame, for the ink drawn by the word. None for a piece with nothing to draw.
        var wordStarts: [CGFloat] = [0]
        /// How wide the piece's chord is, with the gap after it: it can reach over more words than its own. 0 without one.
        var chordWidth: CGFloat = 0
    }

    var kind: Kind
    /// With the gap under the line.
    var height: CGFloat
    /// The gap under the line, in the height.
    var gap: CGFloat = 0
    var items: [Item] = []
    var note: CGRect?

    /// A bar row in a lyrics-only chart: nothing is drawn, not even a gap.
    var isHidden: Bool { kind == .barRow && height == 0 }
}

/// Puts each subview at a planned frame and gives the layout a planned size: it measures nothing.
struct PLPlacedLayout: Layout {
    var frames: [CGRect]
    var size: CGSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { size }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}
