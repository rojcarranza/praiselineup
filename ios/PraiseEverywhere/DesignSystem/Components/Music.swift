import SwiftUI

// MARK: Chord chart

/// Draws a parsed ChordPro chart (ChordKit) at one text size, in one to three columns, with every chord spelled by `display`.
/// A line too long for one row folds under itself between words, with every chord staying over its syllable (PEChartLineLayout).
struct PEChordChart: View {
    var sections: [ChartSectionModel]
    var display: ChordDisplay = .identity
    var lyricsOnly = false
    var showNotes = true
    var size: CGFloat = DesignTokens.chart["chart-size"]!
    var columns = 1
    /// The sections of each column, from ChartFitter; nil splits `sections` evenly over `columns`.
    var columnsContent: [[ChartSectionModel]]?
    var credits: [String] = []
    /// Drawn under the credits in the last column (the Mark ready row), so it takes the room the shorter column has left.
    var footer: AnyView?
    var onChordTap: ((String) -> Void)?
    /// How many beats a bar row without bar lines is cut at: the song's time signature.
    var beatsPerBar = 4
    /// Report where every chord-and-syllable piece stands (InkFramesKey), for the ink drawn on the chart to attach to.
    var reportsInkFrames = false
    /// Edit mode (PLS-112): the chart is drawn word by word, every chord is a button that opens its menu, and with `words` every word is one too.
    var editing: ChartEditing?

    var body: some View {
        let cols = columnsContent ?? ChartColumns.evenSplit(count: sections.count, columns: max(1, columns)).map { $0.map { sections[$0] } }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: size * 2.2) {
                ForEach(Array(cols.enumerated()), id: \.offset) { index, col in
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: size * ChartSpacing.section) {
                            ForEach(Array(col.enumerated()), id: \.offset) { _, section in sectionView(section) }
                        }
                        // The credits and Mark ready stand under the last column, the one the sections fill last (ChartFitter leaves it the room).
                        if index == cols.count - 1 {
                            if !credits.isEmpty {
                                VStack(alignment: .leading, spacing: 2) { ForEach(credits, id: \.self) { Text($0).peText(.caption, color: PEColor.textTertiary) } }
                                    .padding(.top, PESpace.s4)
                            }
                            footer
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    private func sectionView(_ s: ChartSectionModel) -> some View {
        VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
            if s.label != nil || (showNotes && s.note != nil) {
                HStack(spacing: PESpace.s4) {
                    if let label = s.label {
                        Text(label).font(PEFont.sans(700, size * 0.62, relativeTo: .caption)).tracking(size * 0.62 * 0.08)
                            .textCase(.uppercase).foregroundStyle(PEColor.sectionLabel).accessibilityAddTraits(.isHeader)
                    }
                    if showNotes, let note = s.note { noteChip(note) }
                }
            }
            if let again = s.repeatOf {
                HStack(spacing: 6) {
                    PEIcon(name: "repeat-2", size: size * 0.8, color: PEColor.textSecondary)
                    Text(ChartSectionModel.againText(again, count: s.repeatCount)).font(PEFont.sans(600, size * 0.85, relativeTo: .body)).foregroundStyle(PEColor.textSecondary)
                }
            } else {
                ForEach(Array(s.lines.enumerated()), id: \.offset) { i, line in lineView(line, at: InkAnchor(section: s.origin, line: s.lineOffset + i, segment: 0)) }
            }
        }
    }

    private func noteChip(_ text: String) -> some View {
        Text(text).font(PEFont.display(size * 0.72, italic: true, relativeTo: .caption)).foregroundStyle(PEColor.note)
            .padding(.horizontal, 8).padding(.vertical, 1).background(PEColor.noteBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    @ViewBuilder private func lineView(_ line: ChartLineModel, at anchor: InkAnchor) -> some View {
        if let row = BarRow(line, beatsPerBar: beatsPerBar) {
            // A bar row has no lyric to sit over: it is chords on their beats, and a lyrics-only chart leaves it out.
            if !lyricsOnly { barRowView(row).inkFrame(anchor, reports: reportsInkFrames) }
        } else {
            textLineView(line, at: anchor)
        }
    }

    private func barRowView(_ row: BarRow) -> some View {
        PEFlowLayout(alignment: .center, spacing: size * BarGrid.gap, lineSpacing: size * BarGrid.gap) {
            ForEach(Array(row.bars.enumerated()), id: \.offset) { _, bar in
                HStack(spacing: size * BarGrid.cellGap) {
                    ForEach(Array(BarRow.cells(of: bar).enumerated()), id: \.offset) { _, cell in
                        if let cell { chordView(cell) } else { Text("–").font(PEFont.sans(600, size * 0.92, relativeTo: .body)).foregroundStyle(PEColor.textTertiary) }
                    }
                }
                .padding(.horizontal, size * BarGrid.padH).padding(.vertical, size * BarGrid.padV)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(PEColor.borderStrong, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(BarRow.cells(of: bar).map { $0.map { "chord \(display.name(for: $0))" } ?? "held" }.joined(separator: ", "))
            }
            if let extra = row.extra { Text(extra).font(PEFont.sans(600, size * 0.8, relativeTo: .body)).foregroundStyle(PEColor.textSecondary) }
        }
        .padding(.bottom, size * ChartSpacing.underChord)
    }

    @ViewBuilder private func textLineView(_ line: ChartLineModel, at anchor: InkAnchor) -> some View {
        let hasChords = !lyricsOnly && line.hasChords
        if editing != nil {
            // Editing, the line is always word by word, so every word is a place a chord can go.
            wrappedLine(line, hasChords: hasChords, at: anchor)
                .padding(.bottom, size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric))
        } else {
            ViewThatFits(in: .horizontal) {
                // On one row each segment stays whole under its chord.
                PEFlowLayout(alignment: .bottom, spacing: 0) {
                    ForEach(Array(line.segments.enumerated()), id: \.offset) { index, seg in
                        readAsText(chord: seg.chord, mark: seg.mark, text: seg.text, hasChords: hasChords) {
                            VStack(alignment: .leading, spacing: 0) {
                                if hasChords { chordView(seg.chord, mark: seg.mark) }
                                lyricText(seg.text, hasChords: hasChords)
                            }
                            .fixedSize()
                        }
                        .inkFrame(anchor.segment(index), reports: reportsInkFrames)
                    }
                    if showNotes, let note = line.note { noteChip(note).padding(.leading, size * 0.6) }
                }
                // Too long for one row: the same line word by word, which can break between words.
                wrappedLine(line, hasChords: hasChords, at: anchor)
            }
            .padding(.bottom, size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric))
        }
    }

    private func wrappedLine(_ line: ChartLineModel, hasChords: Bool, at anchor: InkAnchor) -> some View {
        let pieces = line.pieces(showingChords: hasChords)
        return PEChartLineLayout(pieces: pieces) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                let at = anchor.segment(piece.segment)
                if let chord = piece.chord {
                    if let editing {
                        editChord(ChartChordTarget(anchor: at, chord: chord, mark: piece.mark, offset: piece.offset), editing)
                            .fixedSize(horizontal: false, vertical: true).inkFrame(at, reports: reportsInkFrames)
                    } else {
                        chordView(chord, mark: piece.mark).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true).inkFrame(at, reports: reportsInkFrames)
                    }
                }
                if let editing {
                    editWord(piece, at: at, hasChords: hasChords, spoken: Self.spokenWord(pieces, at: index), editing)
                        .inkFrame(at, reports: reportsInkFrames && piece.chord == nil)
                } else {
                    readAsText(chord: piece.chord, mark: piece.mark, text: piece.text, hasChords: hasChords) {
                        lyricText(piece.text, hasChords: hasChords).fixedSize(horizontal: false, vertical: true)
                    }
                    .inkFrame(at, reports: reportsInkFrames && piece.chord == nil)
                }
            }
            if showNotes, let note = line.note { noteChip(note).padding(.leading, size * 0.6) }
        }
    }

    private func chordView(_ chord: String?, mark: ChordMarkKind? = nil) -> some View {
        let name = chord.map(display.name(for:))
        // Bars, "N.C." and directions such as "(To Chorus)" share the chord row on imported sheets and have no diagram.
        let isChord = chord.flatMap(display.chord(for:)) != nil
        return Group {
            if let name, let onChordTap, isChord {
                Button { onChordTap(name) } label: { chordText(name, mark: mark) }.buttonStyle(.plain)
            } else {
                chordText(name ?? " ", mark: mark)
            }
        }
        .frame(minHeight: size * ChartSpacing.chordRow, alignment: .bottomLeading)
    }

    // MARK: Editing (PLS-112)

    /// A chord in edit mode: a pill that opens the chord's menu. A hidden chord stands as a ghost, so it can be brought back; the chord whose menu
    /// is open, or that is on its way to another word, is outlined. To VoiceOver it is the chord's text, as on the chart, with Edit chord as its action.
    private func editChord(_ target: ChartChordTarget, _ editing: ChartEditing) -> some View {
        let name = display.name(for: target.chord)
        let lit = editing.selected == target.anchor || editing.moving == target.anchor
        let ghost = target.mark == .hide
        return Button { editing.onChord(target) } label: {
            chordText(name, mark: target.mark)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(PEColor.accentSoft.opacity(lit ? 1 : 0.6)))
                .overlay {
                    if lit || ghost {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(PEColor.accent, style: StrokeStyle(lineWidth: 1.5, dash: ghost && !lit ? [3, 3] : []))
                    }
                }
                .padding(.horizontal, -5).padding(.vertical, -2)
                .frame(minHeight: size * ChartSpacing.chordRow, alignment: .bottomLeading)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(chord: target.chord, mark: target.mark, text: "", hasChords: true))
        .accessibilityAddTraits(.isStaticText).accessibilityRemoveTraits(.isButton)
        .accessibilityIdentifier("edit-chord")
        .accessibilityAction(named: "Edit chord") { editing.onChord(target) }
    }

    /// What VoiceOver reads for a word piece in edit mode: the word, or for a syllable a chord cuts off, the syllable and the word it is part
    /// of ("lieved, end of believed"), so a part of a word still reads as words.
    static func spokenWord(_ pieces: [ChartLinePiece], at index: Int) -> String {
        var start = index
        while start > 0, !pieces[start].startsWord { start -= 1 }
        var end = index
        while end + 1 < pieces.count, !pieces[end + 1].startsWord { end += 1 }
        let syllable = pieces[index].text.trimmingCharacters(in: .whitespaces)
        guard start < end, !syllable.isEmpty else { return syllable }
        let whole = pieces[start...end].map(\.text).joined().trimmingCharacters(in: .whitespaces)
        if index == start { return "\(syllable), start of \(whole)" }
        if index == end { return "\(syllable), end of \(whole)" }
        return "\(syllable), in \(whole)"
    }

    /// A word in edit mode. Editing for everyone it is a button too, and while a chord is being moved it shows as a place to put it. To VoiceOver
    /// it is the word's text and the chord it is under ("Amazing, under G"), with its menu as an action; never a button, as a syllable is no
    /// target. A piece with no words, the place a chord stands alone, is nothing to VoiceOver.
    private func editWord(_ piece: ChartLinePiece, at anchor: InkAnchor, hasChords: Bool, spoken: String, _ editing: ChartEditing) -> some View {
        let word = ChartWordTarget(anchor: anchor, offset: piece.offset, text: piece.text)
        let moving = editing.moving != nil
        let label = piece.chord.map { "\(spoken), under \(display.name(for: $0))" } ?? spoken
        return Group {
            if editing.words {
                Button { editing.onWord(word) } label: {
                    lyricText(piece.text, hasChords: hasChords).fixedSize(horizontal: false, vertical: true)
                        .overlay(alignment: .bottom) {
                            if moving, !piece.text.trimmingCharacters(in: .whitespaces).isEmpty {
                                Rectangle().fill(PEColor.accent).frame(height: 2).padding(.trailing, piece.text.last?.isWhitespace == true ? size * 0.3 : 0)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                lyricText(piece.text, hasChords: hasChords).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHidden(word.word.isEmpty)
        .accessibilityAddTraits(.isStaticText).accessibilityRemoveTraits(.isButton)
        .accessibilityActions {
            if editing.words { Button(moving ? "Move the chord here" : "Edit word") { editing.onWord(word) } }
        }
    }

    private func lyricText(_ text: String, hasChords: Bool) -> some View {
        Text(text.isEmpty && hasChords ? " " : text).font(PEFont.sans(400, size, relativeTo: .body)).foregroundStyle(PEColor.lyric)
    }

    private func readAsText(chord: String?, mark: ChordMarkKind? = nil, text: String, hasChords: Bool, @ViewBuilder content: () -> some View) -> some View {
        content()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText(chord: chord, mark: mark, text: text, hasChords: hasChords))
            // Read as text (a syllable is no button); a chord's diagram opens from an action instead of a tiny target.
            .accessibilityAddTraits(.isStaticText)
            .accessibilityActions {
                if hasChords, let name = chord.map(display.name(for:)), let onChordTap, chord.flatMap(display.chord(for:)) != nil {
                    Button("Show chord diagram") { onChordTap(name) }
                }
            }
    }

    /// A chord's name. A struck chord is grey with a line through it; a chord played in another's place carries a dotted line under it; a hidden
    /// chord, shown only while editing, is faded.
    private func chordText(_ name: String, mark: ChordMarkKind? = nil) -> some View {
        let struck = mark == .strike
        var swapped = false
        if case .play = mark { swapped = true }
        return Text(name).font(PEFont.sans(Int(DesignTokens.chart["chord-weight"]!), size * DesignTokens.chart["chord-scale"]!, relativeTo: .body))
            .strikethrough(struck, color: PEColor.textTertiary)
            .underline(swapped, pattern: .dot, color: PEColor.chord)
            .foregroundStyle(struck ? PEColor.textTertiary : PEColor.chord)
            .opacity(mark == .hide ? 0.45 : 1)
            .padding(.trailing, name == " " ? 0 : size * 0.35)
    }

    private func accessibilityText(chord: String?, mark: ChordMarkKind? = nil, text: String, hasChords: Bool) -> String {
        let name = hasChords ? chord.map(display.name(for:)) : nil
        let isChord = chord.flatMap(display.chord(for:)) != nil
        var chordPart = name.map { isChord ? "chord \($0)" : $0 }
        if let part = chordPart {
            switch mark {
            case .strike: chordPart = part + ", struck through for you"
            case .hide: chordPart = part + ", hidden for you"
            case .play(let team): chordPart = part + " for you, the team plays \(display.name(for: team))"
            case nil: break
            }
        }
        return [chordPart, text.isEmpty ? nil : text].compactMap { $0 }.joined(separator: " ")
    }
}

/// A chord tapped on the chart in edit mode (PLS-112).
struct ChartChordTarget: Hashable {
    var anchor: InkAnchor
    /// The chord as the chart writes it where it was tapped: for a swapped chord, the one played.
    var chord: String
    var mark: ChordMarkKind?
    /// Where the chord stands in its line's words, in characters.
    var offset: Int
    /// The team's chord: the one under a swap.
    var teamChord: String { if case .play(let team) = mark { team } else { chord } }
}

/// A word tapped on the chart in edit mode.
struct ChartWordTarget: Hashable {
    var anchor: InkAnchor
    var offset: Int
    /// The word with the spaces after it, as the line holds it.
    var text: String
    var word: String { text.trimmingCharacters(in: .whitespaces) }
}

/// What the chart does in edit mode: who hears of a tapped chord or word, which chord is lit, and whether words are targets too.
struct ChartEditing {
    /// Editing for everyone: words open their menu, and take a chord on the move.
    var words = false
    /// The chord whose menu is open.
    var selected: InkAnchor?
    /// A chord on its way to another word.
    var moving: InkAnchor?
    var onChord: (ChartChordTarget) -> Void
    var onWord: (ChartWordTarget) -> Void
}

/// The vertical spacing of a chart, in text sizes. ChartFitter measures the same gaps, and stage mode draws them too.
enum ChartSpacing {
    /// Between a section's label and its lines, and between its lines.
    static let line: CGFloat = 0.2
    /// The least height of a row of chords.
    static let chordRow: CGFloat = 1.1
    /// Under a line that has chords, and under one that has none.
    static let underChord: CGFloat = 0.12
    static let underLyric: CGFloat = 0.1
    /// Between the sections of a column.
    static let section: CGFloat = 0.75
}

/// The spacing of a bar grid, in text sizes; ChartFitter measures the same boxes.
enum BarGrid {
    static let gap: CGFloat = 0.4
    static let cellGap: CGFloat = 0.2
    static let padH: CGFloat = 0.5
    static let padV: CGFloat = 0.25
}

extension ChartSectionModel {
    /// "Chorus 1 again", with "×2" when the sheet repeats it twice.
    static func againText(_ again: String, count: Int?) -> String {
        let name = withoutCount(again)
        return count.map { "\(name) again ×\($0)" } ?? "\(name) again"
    }
}

enum ChartColumns {
    /// Sections split as evenly as the design's reference did: the first column takes the extra one.
    static func evenSplit(count: Int, columns: Int) -> [[Int]] {
        guard columns > 1, count > 0 else { return [Array(0..<count)] }
        let per = Int((Double(count) / Double(columns)).rounded(.up))
        return stride(from: 0, to: count, by: max(per, 1)).map { Array($0..<min($0 + per, count)) }
    }
}

/// Wraps its children onto new lines, aligning each line to its bottom edge (so chords sit above their syllable).
struct PEFlowLayout: Layout {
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
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        var rowStart = 0, rows: [Range<Int>] = []
        func closeRow() {
            for i in rowStart..<frames.count { frames[i].origin.y = y + rowH - frames[i].height }
            y += rowH; rows.append(rowStart..<frames.count); rowStart = frames.count
        }
        for s in subviews {
            var sz = s.sizeThatFits(.unspecified)
            // A child wider than the line takes the line's width and wraps, so it cannot push the page past the screen (PREB-49). A chart syllable is fixed and keeps its own.
            if sz.width > width { sz = s.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0 && x + sz.width > width + 0.5 { closeRow(); y += lineSpacing; x = 0; rowH = 0 }
            frames.append(CGRect(x: x, y: 0, width: sz.width, height: sz.height))
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxW = max(maxW, x - spacing)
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
    }

    struct Placement: Equatable {
        var row: Int
        var x: CGFloat
    }

    private struct Row {
        var x: CGFloat = 0, chordEnd: CGFloat = 0
        var isEmpty: Bool { x == 0 && chordEnd == 0 }
        var right: CGFloat { max(x, chordEnd) }

        /// Takes in an item and returns where it starts. Words run on under a chord wider than its own word, as they do in one segment;
        /// only the next chord has to clear it.
        @discardableResult mutating func take(_ item: Item) -> CGFloat {
            let start = item.chordWidth > 0 ? max(x, chordEnd) : x
            x = start + item.width
            if item.chordWidth > 0 { chordEnd = start + item.chordWidth }
            return start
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
        var row = 0, current = Row()
        for word in words(items) {
            if !current.isEmpty, current.right(after: word) > width { row += 1; current = Row() }
            for item in word {
                if !current.isEmpty, current.right(after: CollectionOfOne(item)) > width { row += 1; current = Row() }
                placed.append(Placement(row: row, x: current.take(item)))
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
/// piece has one, then its lyric, and last the line's note if it shows one. Chord and lyric are separate subviews so a chord can stand
/// wider than its word without pushing the next word away. A row with no chord leaves out the chord row.
struct PEChartLineLayout: Layout {
    var pieces: [ChartLinePiece]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, frame) in arrange(width: bounds.width, subviews: subviews).frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        // A piece wider than the row takes the row's width and wraps, so it cannot push the page past the screen (PREB-55).
        let sizes = subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            return size.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : size
        }
        var items: [ChartLineWrap.Item] = []
        var parts: [(chord: Int?, lyric: Int)] = []
        var next = 0
        for piece in pieces {
            let chord = piece.chord == nil ? nil : next
            if chord != nil { next += 1 }
            items.append(ChartLineWrap.Item(width: sizes[next].width, chordWidth: chord.map { sizes[$0].width } ?? 0, startsWord: piece.startsWord))
            parts.append((chord, next))
            next += 1
        }
        if next < sizes.count {
            items.append(ChartLineWrap.Item(width: sizes[next].width))
            parts.append((nil, next))
        }
        let placed = ChartLineWrap.place(items, in: width)
        var frames = [CGRect](repeating: .zero, count: sizes.count)
        var y: CGFloat = 0, maxWidth: CGFloat = 0
        var start = 0
        while start < placed.count {
            let row = start..<(placed[start...].firstIndex { $0.row != placed[start].row } ?? placed.count)
            let chordHeight = row.compactMap { parts[$0].chord.map { sizes[$0].height } }.max() ?? 0
            let lyricHeight = row.map { sizes[parts[$0].lyric].height }.max() ?? 0
            for i in row {
                let x = placed[i].x, lyric = parts[i].lyric
                frames[lyric] = CGRect(origin: CGPoint(x: x, y: y + chordHeight + lyricHeight - sizes[lyric].height), size: sizes[lyric])
                maxWidth = max(maxWidth, x + sizes[lyric].width)
                if let chord = parts[i].chord {
                    frames[chord] = CGRect(origin: CGPoint(x: x, y: y + chordHeight - sizes[chord].height), size: sizes[chord])
                    maxWidth = max(maxWidth, x + sizes[chord].width)
                }
            }
            y += chordHeight + lyricHeight
            start = row.upperBound
        }
        return (CGSize(width: maxWidth, height: y), frames)
    }
}

// MARK: Chord diagram

struct PEFret: Hashable { let value: Int  // -1 muted, 0 open, n fret
    static let muted = PEFret(value: -1)
}

struct PEChordDiagram: View {
    let name: String
    /// Low string to high string; -1 is muted, 0 is open.
    var frets: [Int]
    var fingers: [Int] = []
    var baseFret = 1
    var barre: (fret: Int, from: Int, to: Int)?
    var width: CGFloat = 120
    var showName = true

    var body: some View {
        let strings = 6, rows = 5, pad: CGFloat = 14, top: CGFloat = 22
        let gw = width - pad * 2, cell = gw / CGFloat(strings - 1), rowH = cell * 1.15, gh = rowH * CGFloat(rows)
        let height = top + gh + 14
        func x(_ i: Int) -> CGFloat { pad + CGFloat(i) * cell }
        func y(_ f: Int) -> CGFloat { top + (CGFloat(f - baseFret) + 0.5) * rowH }
        return VStack(spacing: 6) {
            if showName { Text(name).font(PEFont.sans(700, 20, relativeTo: .title3)).foregroundStyle(PEColor.chord) }
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    let ink = PEColor.textPrimary, strong = PEColor.borderStrong, secondary = PEColor.textSecondary
                    if baseFret == 1 {
                        ctx.fill(Path(roundedRect: CGRect(x: pad - 1, y: top - 4, width: gw + 2, height: 4), cornerRadius: 1), with: .color(ink))
                    }
                    for r in 0...rows {
                        var p = Path(); p.move(to: CGPoint(x: pad, y: top + CGFloat(r) * rowH)); p.addLine(to: CGPoint(x: pad + gw, y: top + CGFloat(r) * rowH))
                        ctx.stroke(p, with: .color(strong), lineWidth: 1)
                    }
                    for s in 0..<strings {
                        var p = Path(); p.move(to: CGPoint(x: x(s), y: top)); p.addLine(to: CGPoint(x: x(s), y: top + gh))
                        ctx.stroke(p, with: .color(secondary), lineWidth: 1.2)
                    }
                    if let b = barre {
                        let r = CGRect(x: x(b.from) - cell * 0.32, y: y(b.fret) - cell * 0.32, width: x(b.to) - x(b.from) + cell * 0.64, height: cell * 0.64)
                        ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.32), with: .color(PEColor.accent))
                    }
                    for (s, f) in frets.enumerated() where f == 0 {
                        ctx.stroke(Path(ellipseIn: CGRect(x: x(s) - 3.6, y: top - 12 - 3.6, width: 7.2, height: 7.2)), with: .color(secondary), lineWidth: 1.3)
                    }
                    for (s, f) in frets.enumerated() where f > 0 {
                        let c = CGRect(x: x(s) - cell * 0.36, y: y(f) - cell * 0.36, width: cell * 0.72, height: cell * 0.72)
                        ctx.fill(Path(ellipseIn: c), with: .color(PEColor.accent))
                    }
                }
                .frame(width: width, height: height)
                ForEach(Array(frets.enumerated()), id: \.offset) { s, f in
                    if f < 0 { Text("×").font(PEFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(PEColor.textTertiary).position(x: x(s), y: top - 9) }
                    else if f > 0, s < fingers.count, fingers[s] > 0 {
                        Text("\(fingers[s])").font(PEFont.sans(700, cell * 0.42, relativeTo: .caption)).foregroundStyle(PEColor.textOnAccent).position(x: x(s), y: y(f))
                    }
                }
                if baseFret > 1 { Text("\(baseFret)fr").font(PEFont.sans(400, 11, relativeTo: .caption)).foregroundStyle(PEColor.textSecondary).position(x: 12, y: top + rowH * 0.62) }
            }
            .frame(width: width, height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) chord diagram. \(frets.map { $0 < 0 ? "muted" : $0 == 0 ? "open" : "fret \($0)" }.joined(separator: ", "))")
    }
}

// MARK: Key picker

struct PEKeyPicker: View {
    @Binding var value: String
    var original: String
    static let keys = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Six keys to a row at every text size, each name on one line, scaled down if its share is too narrow (PREB-42). "Orig" sits inside the
    /// key's bottom edge; at the accessibility text sizes it would cover the name, so there it takes its own line and its row grows to match.
    private func keyLabel(_ k: String, on: Bool, orig: Bool) -> some View {
        let name = Text(k).font(PEFont.sans(700, 19, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? PEColor.textOnAccent : PEColor.textPrimary)
        let origTag = Text("Orig").font(PEFont.sans(600, 9, relativeTo: .caption)).textCase(.uppercase).tracking(0.4).lineLimit(1).minimumScaleFactor(0.4)
            .foregroundStyle(on ? PEColor.textOnAccent : PEColor.accent)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    name
                    if orig { origTag }
                }
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
            } else {
                name.frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(alignment: .bottom) { if orig { origTag.padding(.bottom, 3) } }
            }
        }
    }

    var body: some View {
        let i = Self.keys.firstIndex(of: value) ?? 0
        VStack(spacing: PESpace.s5) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: PESpace.s4), count: 6), spacing: PESpace.s4) {
                ForEach(Self.keys, id: \.self) { k in
                    let on = k == value, orig = k == original
                    Button { value = k } label: {
                        keyLabel(k, on: on, orig: orig)
                            .background(on ? PEColor.accent : PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay { if !on { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(orig ? PEColor.accent : PEColor.borderSubtle, lineWidth: orig ? 1.5 : 1) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PEPressStyle(scale: PELayout.pressScale, dims: false))
                    .accessibilityLabel(orig ? "\(k), original key" : k)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            PEFitRow(spacing: PESpace.s4) {
                step("minus", "½ step down") { value = Self.keys[(i + 11) % 12] }
                step("rotate-ccw", "Original", tint: true) { value = original }.disabled(value == original)
                step("plus", "½ step up") { value = Self.keys[(i + 1) % 12] }
            }
        }
    }

    private func step(_ icon: String, _ label: String, tint: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                PEIcon(name: icon, size: 16, color: tint ? PEColor.accent : PEColor.textPrimary)
                Text(icon == "rotate-ccw" ? "Original" : "½ step").font(PEFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(tint ? PEColor.accent : PEColor.textPrimary)
            }
            .frame(maxWidth: .infinity, minHeight: PELayout.hitMin)
            .background(PEColor.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PEPressStyle(scale: PELayout.pressScale))
        .accessibilityLabel(label)
    }
}

// MARK: Beat lights

struct PEBeatLights: View {
    var beats = 4
    /// -1 when stopped.
    var current = -1
    var size: CGFloat = 10
    /// Every how many beats a long light is drawn after the first; 0 for the first alone.
    var group = 0

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(0..<beats, id: \.self) { i in
                let on = i == current, first = i == 0 || (group > 0 && i % group == 0)
                Capsule()
                    .fill(on ? (first ? PEColor.palette("dawn-400") : PEColor.accent) : PEColor.borderStrong)
                    .frame(width: first ? size * 2 : size, height: size)
                    .overlay { if on { Capsule().stroke(first ? PEColor.palette("dawn-400").opacity(0.25) : PEColor.focusRing, lineWidth: 3) } }
                    .animation(on ? nil : .easeOut(duration: PEMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Metronome bar

struct PEMetronomeBar: View {
    @Binding var bpm: Int
    var teamBpm: Int?
    var time = "4/4"
    var playing = false
    var beat = -1
    var countIn = false
    var autoScroll: Bool?
    var onToggle: () -> Void = {}
    var onTap: (() -> Void)?
    var onAutoScroll: (() -> Void)?
    var onSound: (() -> Void)?

    private var personal: Bool { teamBpm != nil && teamBpm != bpm }

    var body: some View {
        VStack(spacing: PESpace.s4) {
            HStack(spacing: 10) {
                Button(action: onToggle) {
                    PEIcon(name: playing ? "pause" : "play", size: 22, color: PEColor.textOnAccent).frame(width: 48, height: 48)
                        .background(PEColor.accent, in: Circle()).peShadow(.accent)
                        .frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin)
                }
                .buttonStyle(PEPressStyle(scale: 0.94, dims: false))
                .accessibilityLabel(playing ? "Stop click" : "Start click")
                VStack(alignment: .leading, spacing: 6) {
                    PEBeatLights(beats: Meter(time: time).lights, current: playing ? beat : -1, size: 9, group: Meter(time: time).lightGroup)
                    Text(countIn ? "Count-in…" : personal ? "Practising at \(bpm), team tempo \(teamBpm ?? bpm)" : "\(time) · team tempo")
                        .peText(.caption, color: personal ? PEColor.warningSoftText : PEColor.textSecondary).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                small("minus", "Slower") { bpm -= 1 }
                VStack(spacing: 0) {
                    Text("\(bpm)").font(PEFont.sans(700, 20, relativeTo: .title3)).monospacedDigit().foregroundStyle(PEColor.textPrimary)
                    Text("BPM").font(PEFont.sans(600, 9, relativeTo: .caption)).tracking(0.5).foregroundStyle(PEColor.textSecondary)
                }
                .frame(minWidth: 38).accessibilityElement(children: .combine).accessibilityLabel("\(bpm) beats per minute")
                small("plus", "Faster") { bpm += 1 }
            }
            if onTap != nil || onAutoScroll != nil || onSound != nil || personal {
                HStack(spacing: 6) {
                    if let onTap { pill("Tap tempo", action: onTap) }
                    if let onAutoScroll {
                        pill("Auto-scroll", icon: "arrow-down-to-line", on: autoScroll == true, action: onAutoScroll)
                    }
                    if let onSound { pill("Sound", icon: "audio-lines", action: onSound) }
                    if personal, let teamBpm { pill("Team tempo", warn: true) { bpm = teamBpm } }
                }
            }
        }
        .padding(PESpace.s5 - 2)
        .peGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func small(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PEIcon(name: icon, size: 15, color: PEColor.textPrimary).frame(width: 32, height: 32).background(PEColor.surfaceSunken, in: Circle())
                .frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PEPressStyle(scale: 0.94)).accessibilityLabel(label)
    }

    private func pill(_ text: String, icon: String? = nil, on: Bool = false, warn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { PEIcon(name: icon, size: 14, color: on ? PEColor.accentSoftText : PEColor.textPrimary) }
                Text(text).font(PEFont.sans(600, 13, relativeTo: .footnote))
            }
            .foregroundStyle(warn ? PEColor.warningSoftText : on ? PEColor.accentSoftText : PEColor.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(warn ? PEColor.warningSoft : on ? PEColor.accentSoft : PEColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle(scale: PELayout.pressScale))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Tempo panel

func peTempoName(_ bpm: Int) -> String {
    let names: [(Int, String)] = [(40, "Grave"), (60, "Largo"), (66, "Larghetto"), (76, "Adagio"), (108, "Andante"), (120, "Moderato"), (156, "Allegro"), (176, "Vivace"), (200, "Presto"), (999, "Prestissimo")]
    return names.first { bpm < $0.0 }?.1 ?? "Prestissimo"
}

struct PETempoPanel: View {
    var title: String?
    var feel: String?
    @Binding var bpm: Int
    var teamBpm: Int?
    var time = "4/4"
    var subdivision: String?
    var countIn: Int?
    var playing = false
    var beat = -1
    var large = false
    var locked = false
    var nextLabel: String?
    var onToggle: () -> Void = {}
    var onTap: (() -> Void)?
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var showsPrev = true
    var showsNext = true
    var onSaveTeam: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var personal: Bool { teamBpm != nil && teamBpm != bpm }
    private var meter: Meter { Meter(time: time) }

    var body: some View {
        VStack(spacing: large ? PESpace.s6 : PESpace.s5 - 2) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    PEWholeWords(title).font(PEFont.display(large ? 24 : 18, relativeTo: .title2)).foregroundStyle(PEColor.textPrimary).lineLimit(2)
                    if let feel { PEWholeWords(feel).peText(.footnote, color: PEColor.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            PETempoBeats(beats: meter.lights, current: playing ? beat : -1, large: large, group: meter.lightGroup)
            HStack(spacing: PESpace.s5) {
                if !locked { round("minus", "Slower", large ? 52 : 40) { bpm -= 1 } }
                VStack(spacing: 4) {
                    Text("\(bpm)").font(PEFont.sans(700, large ? 72 : 48, relativeTo: .largeTitle)).monospacedDigit().tracking(-1.5)
                        .foregroundStyle(personal ? PEColor.warningSoftText : PEColor.textPrimary).minimumScaleFactor(0.5).lineLimit(1)
                    if !wordsUnder { tempoWords }
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine).accessibilityLabel(wordsUnder ? "\(bpm) beats per minute" : "\(bpm) beats per minute, \(peTempoName(bpm))")
                if !locked { round("plus", "Faster", large ? 52 : 40) { bpm += 1 } }
            }
            if wordsUnder { tempoWords.accessibilityLabel(peTempoName(bpm)) }
            chipRow {
                chip(time)
                if let subdivision { chip(subdivision) }
                if let countIn, countIn > 0 { chip("\(countIn)-bar count-in") }
                if personal, let teamBpm { chip("Team tempo \(teamBpm)", warn: true) }
            }
            if personal && !locked, let teamBpm {
                teamRow {
                    wide("Back to \(teamBpm)", tint: false) { bpm = teamBpm }
                    if let onSaveTeam { wide("Save \(bpm) for team", tint: true, action: onSaveTeam) }
                }
            }
            transport
            if let nextLabel { PEWholeWords("Next: \(nextLabel)").peText(.footnote, color: PEColor.textSecondary).multilineTextAlignment(.center) }
        }
        .padding(large ? 20 : 14)
        .background(PEColor.surfaceRaised, in: RoundedRectangle(cornerRadius: large ? 28 : 24, style: .continuous))
        .peShadow(.raised)
    }

    // At the accessibility text sizes the panel keeps every word whole on an iPhone (PREB-53): the tempo's words take the panel's width under
    // the number and its buttons, the chips and the team buttons go onto more lines, and Tap goes under the other buttons where it does not fit beside them.
    private var wordsUnder: Bool { typeSize.isAccessibilitySize }
    private var chipRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(PEFlowLayout(spacing: 6, lineSpacing: 6, centersLines: true)) : AnyLayout(HStackLayout(spacing: 6)) }
    private var teamRow: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(PEFitRow(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6)) }

    private var tempoWords: some View {
        PEWholeWords("BPM · \(peTempoName(bpm))").font(PEFont.sans(600, 11, relativeTo: .caption)).tracking(1.1).textCase(.uppercase).foregroundStyle(PEColor.textSecondary)
    }

    @ViewBuilder private var transport: some View {
        let spacing = large ? 18 : PESpace.s5
        if typeSize.isAccessibilitySize {
            PEBesideOrUnder(spacing: spacing, underSpacing: PESpace.s3, underAlignment: .center) {
                HStack(spacing: spacing) {
                    previousButton
                    playButton
                    nextButton
                }
                tapButton
            }
        } else {
            HStack(spacing: spacing) {
                previousButton
                tapButton
                playButton
                nextButton
            }
        }
    }

    @ViewBuilder private var previousButton: some View {
        if showsPrev { round("skip-back", "Previous song", large ? 52 : 40, action: onPrev ?? {}).disabled(onPrev == nil).opacity(onPrev == nil ? 0.3 : 1) }
    }

    @ViewBuilder private var nextButton: some View {
        if showsNext { round("skip-forward", "Next song", large ? 52 : 40, action: onNext ?? {}).disabled(onNext == nil).opacity(onNext == nil ? 0.3 : 1) }
    }

    @ViewBuilder private var tapButton: some View {
        if let onTap, !locked {
            Button(action: onTap) {
                PEWholeWords("Tap").font(PEFont.sans(600, 15, relativeTo: .body)).foregroundStyle(PEColor.textPrimary).padding(.horizontal, 18)
                    .frame(minHeight: large ? 52 : 44).background(PEColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(PEPressStyle()).accessibilityLabel("Tap tempo")
        }
    }

    private var playButton: some View {
        Button(action: onToggle) {
            PEIcon(name: playing ? "square" : "play", size: (large ? 76 : 56) * 0.42, color: PEColor.textOnAccent)
                .frame(width: large ? 76 : 56, height: large ? 76 : 56).background(PEColor.accent, in: Circle()).peShadow(.accent)
        }
        .buttonStyle(PEPressStyle(scale: 0.94, dims: false)).accessibilityLabel(playing ? "Stop click" : "Start click")
    }

    private func round(_ icon: String, _ label: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PEIcon(name: icon, size: (size * 0.42).rounded(), color: PEColor.textPrimary).frame(width: size, height: size)
                .background(PEColor.surfaceSunken, in: Circle()).frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PEPressStyle(scale: 0.94)).accessibilityLabel(label)
    }

    private func chip(_ text: String, warn: Bool = false) -> some View {
        PEWholeWords(text).font(PEFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(warn ? PEColor.warningSoftText : PEColor.textSecondary)
            .padding(.horizontal, 10).frame(minHeight: 26).background(warn ? PEColor.warningSoft : PEColor.surfaceSunken, in: Capsule())
    }

    private func wide(_ text: String, tint: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PEWholeWords(text).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(tint ? PEColor.accentSoftText : PEColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 36).background(tint ? PEColor.accentSoft : PEColor.surfaceSunken, in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle())
    }
}

/// The tempo panel's beat blocks: beat 1 has a gold top edge, and the beat sounding lights, gold on beat 1.
struct PETempoBeats: View {
    var beats: Int
    var current = -1
    var large = false
    /// Every how many beats a gold-topped block is drawn after the first; 0 for the first alone.
    var group = 0

    var body: some View {
        let radius: CGFloat = large ? 12 : 9
        HStack(spacing: 6) {
            ForEach(0..<beats, id: \.self) { i in
                let on = i == current, first = i == 0 || (group > 0 && i % group == 0)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(on ? (first ? PEColor.palette("dawn-400") : PEColor.accent) : PEColor.surfaceSunken)
                    .overlay(alignment: .top) { if first && !on { UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius).fill(PEColor.palette("dawn-400")).frame(height: 3) } }
                    .frame(height: large ? 34 : 22)
                    .animation(on ? nil : .easeOut(duration: PEMotion.beatFade), value: on)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Ready check

struct PEReadyCheck: View {
    @Binding var ready: Bool
    var showsLabel = true
    var large = false

    var body: some View {
        let h: CGFloat = large ? 56 : 44
        Button { ready.toggle() } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(ready ? PEColor.ready : PEColor.surfaceCard)
                    if !ready { Circle().strokeBorder(PEColor.palette("linen-400"), lineWidth: 1.5) }
                    if ready { PEIcon(name: "check", size: (h - 16) * 0.55, color: .white) }
                }
                .frame(width: h - 16, height: h - 16)
                .scaleEffect(ready ? 1 : 0.92)
                if showsLabel { Text(ready ? "Ready" : "Mark ready").font(PEFont.sans(600, 16, relativeTo: .body)).foregroundStyle(ready ? PEColor.accentSoftText : PEColor.textPrimary) }
            }
            .padding(.leading, 8).padding(.trailing, showsLabel ? 18 : 8)
            .frame(minHeight: h)
            .background(ready ? PEColor.accentSoft : PEColor.surfaceSunken, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle(dims: false))
        .peAnimation(PEMotion.spring, value: ready)
        .accessibilityLabel(showsLabel ? (ready ? "Ready" : "Mark ready") : "Ready for Sunday")
        .accessibilityAddTraits(ready ? .isSelected : [])
    }
}

/// Where each chord-and-syllable piece of the chart stands, reported up to whoever draws ink over it. A segment cut over several rows keeps
/// the first frame reported (its chord, then its first word).
struct InkFramesKey: PreferenceKey {
    static let defaultValue: [InkAnchor: Anchor<CGRect>] = [:]
    static func reduce(value: inout [InkAnchor: Anchor<CGRect>], nextValue: () -> [InkAnchor: Anchor<CGRect>]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

extension InkAnchor {
    func segment(_ index: Int) -> InkAnchor { InkAnchor(section: section, line: line, segment: index) }
}

extension View {
    @ViewBuilder func inkFrame(_ anchor: InkAnchor, reports: Bool) -> some View {
        if reports { anchorPreference(key: InkFramesKey.self, value: .bounds) { [anchor: $0] } } else { self }
    }
}
