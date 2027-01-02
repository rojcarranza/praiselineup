import ChordKit
import Domain
import SwiftUI
import os

// MARK: Chord chart

/// Draws a parsed ChordPro chart (ChordKit) at one text size, in one to three columns, with every chord spelled by `display`.
/// With a `plan` from the fit (ChartFitter) it places each piece of text at the planned spot and gives each line, heading and the credits their
/// planned height, deciding nothing. Without one, as a card in a list or the edit mode do, a line folds under itself between words, with every
/// chord staying over its syllable (PLChartLineLayout).
struct PLChordChart: View {
    var sections: [ChartSectionModel]
    var display: ChordDisplay = .identity
    var lyricsOnly = false
    var showNotes = true
    var size: CGFloat = DesignTokens.chart["chart-size"]!
    var columns = 1
    /// The sections of each column, from ChartFitter; nil splits `sections` evenly over `columns`.
    var columnsContent: [[ChartSectionModel]]?
    /// Where the fit puts everything at this size in these columns (ChartLayout.plan); nil draws each line word by word at the room it is given.
    var plan: ChartPlan?
    var credits: [String] = []
    /// Drawn under the credits in the last column (the Mark ready row), so it takes the room the shorter column has left.
    var footer: AnyView?
    var onChordTap: ((String) -> Void)?
    /// A tap on a line or a section's heading, with the section (counted before repeats are folded away) and the line, `LineNote.heading` for the
    /// heading: the song page opens a typed note there. nil leaves the chart without it.
    var onNoteTap: ((_ section: Int, _ line: Int) -> Void)?
    /// How many beats a bar row without bar lines is cut at: the song's time signature.
    var beatsPerBar = 4
    /// Report where every chord-and-syllable piece, word and bar stands (InkFramesKey), for the ink drawn on the chart to attach to.
    var reportsInkFrames = false
    /// Edit mode (PLS-112): the chart is drawn word by word, every chord is a button that opens its menu, and with `words` every word is one too.
    var editing: ChartEditing?
    /// The chord sounding now while the click plays (ChordTimeline): drawn lit. A bar row's chord is told by its number in the row.
    var lit: InkAnchor?
    /// While the light follows the click, a tap on a section's name (its `origin`) catches the light up to it instead of opening a note.
    var onSectionTap: ((Int) -> Void)?
    /// What VoiceOver says a section tap does, when the page says more than moving the light (a practice loop, PLS-751): the name in, the action out.
    var sectionTapLabel: ((String) -> String)?
    /// The sections (their `origin`) the recording that plays sings, from its parts, and what a tap on one of their names does: moves the
    /// recording there. A section it does not sing keeps its note tap.
    var partSections: Set<Int> = []
    var onPartTap: ((Int) -> Void)?
    /// A band holds the song, so VoiceOver names the band where this person plays another chord.
    var isBand = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The plan, while it is the plan of what this chart draws. The song page and stage mode change Lyrics only, Notes or the part shown a
    /// render before their refit hands a new plan; for that render the chart is word by word.
    private var activePlan: ChartPlan? {
        let mine = ChartPlan.Inputs(lyricsOnly: lyricsOnly, showNotes: showNotes, beatsPerBar: beatsPerBar, display: display, size: size)
        return plan?.inputs == mine ? plan : nil
    }

    var body: some View {
        let cols = columnsContent ?? ChartColumns.evenSplit(count: sections.count, columns: max(1, columns)).map { $0.map { sections[$0] } }
        VStack(alignment: .leading, spacing: 0) {
            PLChartColumnsLayout(spacing: size * 2.2) {
                ForEach(Array(cols.enumerated()), id: \.offset) { index, col in
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: size * ChartSpacing.section) {
                            ForEach(Array(col.enumerated()), id: \.offset) { i, section in sectionView(section, first: i == 0) }
                        }
                        .plannedHeightCheck(plan: editing == nil ? activePlan : nil, column: col, size: size)
                        // The credits and Mark ready stand under the last column, the one the sections fill last (ChartFitter leaves it the room).
                        if index == cols.count - 1 {
                            if !credits.isEmpty {
                                creditsView
                                    .padding(.top, PLSpace.s4)
                                    .frame(height: activePlan.flatMap { $0.creditsHeight > 0 ? $0.creditsHeight : nil }, alignment: .topLeading)
                            }
                            footer
                        }
                    }
                    // Each column is one group, so the words are read a column at a time: a word's element reaches over its chord's row,
                    // and the rows of two columns that stand a little apart would otherwise be read mixed.
                    .accessibilityElement(children: .contain)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .inkLetters(PLFont.drawnSize(size, relativeTo: .body, typeSize: typeSize), reports: reportsInkFrames)
    }

    private func partTap(_ section: Int) -> ((Int) -> Void)? { partSections.contains(section) ? onPartTap : nil }

    /// A tap on a section's name: catches the light up while it follows the click, else moves the recording to a part it sings, else opens a note.
    private func headingTap(_ section: Int) -> ((_ section: Int, _ line: Int) -> Void)? {
        (onSectionTap ?? partTap(section)).map { tap in { section, _ in tap(section) } } ?? onNoteTap
    }

    private func headingLabel(_ s: ChartSectionModel) -> LocalizedStringKey {
        let name = s.label ?? String(localized: "this section")
        if onSectionTap != nil {
            if let sectionTapLabel { return LocalizedStringKey(sectionTapLabel(name)) }
            return "Move the chord light to \(name)"
        }
        if partTap(s.origin) != nil { return "Move the recording to \(name)" }
        return "Add a note to \(name)"
    }

    /// The credits: with the plan's rows, one fixed-size Text a row, so the chart's height does not depend on how SwiftUI spaces a wrapped
    /// credit; without it, each credit wraps in its own Text.
    @ViewBuilder private var creditsView: some View {
        if let planned = activePlan?.credits, planned.map(\.text) == credits {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(planned.enumerated()), id: \.offset) { _, credit in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(credit.rows.enumerated()), id: \.offset) { i, row in
                            Text(row).plText(.caption, color: PLColor.textTertiary).lineLimit(1).fixedSize()
                                .frame(height: i == credit.rows.count - 1 ? credit.rowHeight : credit.pitch, alignment: .topLeading)
                        }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(credit.text).accessibilityAddTraits(.isStaticText)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(credits, id: \.self) { Text($0).plText(.caption, color: PLColor.textTertiary) }
            }
        }
    }

    /// `first`: the section heads its column, so nothing of the chart stands above it.
    private func sectionView(_ s: ChartSectionModel, first: Bool) -> some View {
        let heading = activePlan?.headings[ChartPlan.headingKey(s)]
        return VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
            if s.label != nil || (showNotes && s.note != nil) {
                // A name never wraps; where the tag and its note do not fit one row, the note stands under the tag.
                labelRow(s, stacked: heading?.header?.stacked)
                    .planned(heading?.header)
                    // The heading's words stand about a text size tall, so its tap also spans the column and the gaps over and under it, which
                    // no other target takes: the gap after the section above (none over a column's first section, whose room above belongs to
                    // the page) and the gap over its first line. The chart lays out as before.
                    .noteTap(
                        headingTap(s.origin), section: s.origin, line: LineNote.heading, label: headingLabel(s),
                        reach: NoteReach(above: first ? 0 : size * ChartSpacing.section, below: size * ChartSpacing.line))
            }
            if s.label == nil, let carried = s.continues {
                // A section the fit split carries its name on, paler, at the top of the next column or page.
                tagRow(carried, continued: true, stacked: heading?.header?.stacked) {
                    Text(ChartSectionModel.continuedWord).font(PLFont.sans(600, size * 0.85, relativeTo: .body)).foregroundStyle(PLColor.textSecondary)
                        .lineLimit(1).fixedSize()
                }
                .planned(heading?.header)
                .accessibilityElement(children: .combine).accessibilityLabel(String(localized: "\(carried), continued")).accessibilityIdentifier(
                    "chart-continued")
            }
            if let again = s.repeatOf {
                tagRow(ChartSectionModel.withoutCount(again), stacked: heading?.again?.stacked) {
                    PLIcon(name: "repeat-2", size: size * 0.8, color: PLColor.textSecondary)
                    Text(ChartSectionModel.againWord(count: s.repeatCount)).font(PLFont.sans(600, size * 0.85, relativeTo: .body)).foregroundStyle(
                        PLColor.textSecondary
                    ).lineLimit(1).fixedSize()
                }
                .planned(heading?.again)
                .accessibilityElement(children: .combine).accessibilityLabel(ChartSectionModel.againText(again, count: s.repeatCount)).accessibilityIdentifier(
                    "chart-repeat")
            } else {
                ForEach(Array(s.lines.enumerated()), id: \.offset) { i, line in
                    lineView(line, at: InkAnchor(section: s.origin, line: s.lineOffset + i, segment: 0))
                        .noteTap(onNoteTap, section: s.origin, line: s.lineOffset + i, label: "Add a note to this line")
                }
            }
        }
    }

    /// A section's name and its note: side by side or the note under the name as the plan says; with no plan, side by side where they fit.
    @ViewBuilder private func labelRow(_ s: ChartSectionModel, stacked: Bool?) -> some View {
        let name = s.label.map { tag($0).accessibilityAddTraits(.isHeader).accessibilityIdentifier("chart-section-name") }
        switch stacked {
        case true?:
            VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
                name
                if showNotes, let note = s.note { noteChip(note) }
            }
        case false?:
            HStack(spacing: PLSpace.s4) {
                name
                if showNotes, let note = s.note { noteChip(note).lineLimit(1).fixedSize() }
            }
        case nil:
            PLFlowLayout(alignment: .center, spacing: PLSpace.s4, lineSpacing: size * ChartSpacing.line) {
                name
                if showNotes, let note = s.note { noteChip(note) }
            }
        }
    }

    /// A section's name as a coloured tag (PLS-585): capitals on a block of the colour of its kind, or, for a part the fit carried on, the
    /// kind's soft fill. The name is always in the tag, so the colour is never the only sign.
    private func tag(_ label: String, continued: Bool = false) -> some View {
        let look = SectionKind(name: label).look
        let tagSize = size * SectionTag.textScale
        return Text(label).font(PLFont.sans(700, tagSize, relativeTo: .caption)).tracking(tagSize * SectionTag.tracking)
            .textCase(.uppercase).foregroundStyle(continued ? look.text : look.glyph).lineLimit(1).fixedSize()
            .padding(.horizontal, size * SectionTag.padH).padding(.vertical, size * SectionTag.padV)
            .background(continued ? look.soft : look.solid, in: RoundedRectangle(cornerRadius: size * SectionTag.radius, style: .continuous))
    }

    /// A tag with its words after it (a repeat's sign and "again", or "continued"), on one row, or the words under the tag as the plan says; with
    /// no plan, under it where they do not fit. The gaps grow with the text size.
    @ViewBuilder private func tagRow<Words: View>(_ label: String, continued: Bool = false, stacked: Bool?, @ViewBuilder words: () -> Words) -> some View {
        let words = words()
        switch stacked {
        case true?:
            VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
                tag(label, continued: continued)
                HStack(spacing: size * SectionTag.rowGap) { words }
            }
        case false?:
            HStack(spacing: size * SectionTag.rowGap) {
                tag(label, continued: continued)
                words
            }
        case nil:
            PLFlowLayout(alignment: .center, spacing: size * SectionTag.rowGap, lineSpacing: size * ChartSpacing.line) {
                tag(label, continued: continued)
                HStack(spacing: size * SectionTag.rowGap) { words }
            }
        }
    }

    private func noteChip(_ text: String) -> some View {
        Text(text).font(PLFont.display(size * 0.72, italic: true, relativeTo: .caption)).foregroundStyle(PLColor.note)
            .padding(.horizontal, 8).padding(.vertical, 1).background(PLColor.noteBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityIdentifier("chart-note")
    }

    @ViewBuilder private func lineView(_ line: ChartLineModel, at anchor: InkAnchor) -> some View {
        if let row = BarRow(line, beatsPerBar: beatsPerBar) {
            // A bar row has no lyric to sit over: it is chords on their beats, and a lyrics-only chart leaves it out.
            if !lyricsOnly {
                barRowView(row, at: anchor).frame(height: activePlan?.lines[line]?.height, alignment: .topLeading).inkFrame(anchor, reports: reportsInkFrames)
            }
        } else {
            textLineView(line, at: anchor)
        }
    }

    private func barRowView(_ row: BarRow, at anchor: InkAnchor) -> some View {
        // Each struck chord's number in the row, in the order ChordTimeline counts them.
        var struck = 0
        let numbers: [[Int?]] = row.bars.map { bar in
            BarRow.cells(of: bar).map { cell in
                guard cell != nil else { return nil }
                defer { struck += 1 }
                return struck
            }
        }
        return PLFlowLayout(alignment: .center, spacing: size * BarGrid.gap, lineSpacing: size * BarGrid.gap) {
            ForEach(Array(row.bars.enumerated()), id: \.offset) { barIndex, bar in
                HStack(spacing: size * BarGrid.cellGap) {
                    ForEach(Array(BarRow.cells(of: bar).enumerated()), id: \.offset) { cellIndex, cell in
                        if let cell {
                            chordView(cell, lit: numbers[barIndex][cellIndex].map { lit == anchor.segment($0) } ?? false)
                        } else {
                            Text("–").font(PLFont.sans(600, size * 0.92, relativeTo: .body)).foregroundStyle(PLColor.textTertiary)
                        }
                    }
                }
                .padding(.horizontal, size * BarGrid.padH).padding(.vertical, size * BarGrid.padV)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(PLColor.borderStrong, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    BarRow.cells(of: bar).map { $0.map { String(localized: "chord \(display.shown(for: $0))") } ?? String(localized: "held") }.joined(
                        separator: ", ")
                )
                .inkWords(anchor, from: barIndex, bar: true, reports: reportsInkFrames)
            }
            if let extra = row.extra {
                Text(extra).font(PLFont.sans(600, size * 0.8, relativeTo: .body)).foregroundStyle(PLColor.textSecondary)
                    .inkWords(anchor, from: row.bars.count, bar: true, reports: reportsInkFrames)
            }
        }
        .padding(.bottom, size * ChartSpacing.underChord)
    }

    @ViewBuilder private func textLineView(_ line: ChartLineModel, at anchor: InkAnchor) -> some View {
        let hasChords = !lyricsOnly && line.hasChords
        if editing == nil, let planned = activePlan?.lines[line] {
            plannedLine(line, planned, hasChords: hasChords, at: anchor)
        } else {
            // Editing, the line is always word by word, so every word is a place a chord can go. Without a plan it is word by word too,
            // folding at the room it is given.
            wrappedLine(line, hasChords: hasChords, at: anchor)
                .padding(.bottom, size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric))
        }
    }

    /// A line as the fit planned it: each piece at its planned frame, the hyphens and the note too, the line as tall as planned. Nothing here
    /// measures: text that draws a pixel wider or taller than planned overlaps its neighbour by that pixel.
    private func plannedLine(_ line: ChartLineModel, _ planned: ChartLinePlan, hasChords: Bool, at anchor: InkAnchor) -> some View {
        let pieces = planned.kind == .wordByWord ? line.pieces(showingChords: hasChords) : []
        let hyphens = planned.items.compactMap(\.hyphen)
        let frames = planned.items.map(\.frame) + hyphens + (planned.note.map { [$0] } ?? [])
        let height = planned.height - planned.gap
        return PLPlacedLayout(frames: frames, size: CGSize(width: frames.map(\.maxX).max() ?? 0, height: height)) {
            ForEach(Array(planned.items.enumerated()), id: \.offset) { _, item in
                plannedItem(line, planned.kind, item, pieces: pieces, hasChords: hasChords, at: anchor)
            }
            ForEach(Array(hyphens.enumerated()), id: \.offset) { _, frame in
                hyphen.frame(width: frame.width, height: frame.height)
            }
            if let note = planned.note, let text = line.note {
                noteChip(text).frame(width: note.width, height: note.height, alignment: .leading)
            }
        }
        .padding(.bottom, planned.gap)
    }

    /// One planned piece: its chord over its words, read as one element, in a frame of the planned size. A word wider than its row wraps inside it.
    private func plannedItem(
        _ line: ChartLineModel, _ kind: ChartLinePlan.Kind, _ item: ChartLinePlan.Item, pieces: [ChartLinePiece], hasChords: Bool, at anchor: InkAnchor
    ) -> some View {
        let chord: String?
        let mark: ChordMarkKind?
        let text: String
        let at: InkAnchor
        let firstWord: Int
        if kind == .wholeSegments {
            let segment = line.segments[item.index]
            (chord, mark, text, at, firstWord) = (segment.chord, segment.mark, segment.text, anchor.segment(item.index), 0)
        } else {
            let piece = pieces[item.index]
            (chord, mark, text, at, firstWord) = (piece.chord, piece.mark, piece.text, anchor.segment(piece.segment), piece.word)
        }
        // A segment on a one-row line reports its whole frame. A piece of a wrapped line reports its chord, or its words where it has no chord:
        // its planned frame is as tall as its row, and ink is stored from the frame's origin, so a frame a chord row higher would move the ink.
        // Its words are reported beside that, in the whole frame, which has every row's words on its bottom edge.
        let wholeFrame = kind == .wholeSegments
        return readAsText(chord: chord, mark: mark, text: text, hasChords: hasChords, lit: lit == at) {
            VStack(alignment: .leading, spacing: 0) {
                if item.chordHeight > 0 {
                    chordView(chord, mark: mark, lit: lit == at).fixedSize(horizontal: !item.chordWraps, vertical: true)
                        .inkFrame(at, reports: reportsInkFrames && !wholeFrame)
                        .frame(height: item.chordHeight, alignment: .bottomLeading)
                }
                lyricText(text, hasChords: hasChords).fixedSize(horizontal: !item.wraps, vertical: true)
                    .inkFrame(at, reports: reportsInkFrames && !wholeFrame && chord == nil)
            }
            .frame(width: item.frame.width, height: item.frame.height, alignment: .bottomLeading)
            // The accessibility frame follows a view's content, not the empty room of its frame, so the whole frame is named.
            .contentShape(.accessibility, Rectangle())
        }
        .inkFrame(at, reports: reportsInkFrames && wholeFrame)
        .inkWords(at, from: firstWord, starts: item.wordStarts, chordWidth: item.chordWidth, reports: reportsInkFrames)
    }

    private func wrappedLine(_ line: ChartLineModel, hasChords: Bool, at anchor: InkAnchor) -> some View {
        let pieces = line.pieces(showingChords: hasChords)
        let joins = hasChords ? SplitWord.joins(pieces) : pieces.map { _ in false }
        return PLChartLineLayout(pieces: pieces, joins: joins) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                let at = anchor.segment(piece.segment)
                if let chord = piece.chord {
                    if let editing {
                        editChord(ChartChordTarget(anchor: at, chord: chord, mark: piece.mark, offset: piece.offset), editing)
                            .fixedSize(horizontal: false, vertical: true).inkFrame(at, reports: reportsInkFrames)
                    } else {
                        chordView(chord, mark: piece.mark, lit: lit == at).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true).inkFrame(
                            at, reports: reportsInkFrames)
                    }
                }
                if joins[index] { hyphen }
                if let editing {
                    editWord(piece, at: at, hasChords: hasChords, spoken: Self.spokenWord(pieces, at: index), editing)
                        .inkFrame(at, reports: reportsInkFrames && piece.chord == nil)
                        .inkWords(at, from: piece.word, reports: reportsInkFrames)
                } else {
                    // The chord is spoken with its word ("chord G mazing"), so it is hidden from VoiceOver and the word's element must
                    // cover the chord's row too: the accessibility audit's element check reads a chord's glyph as text with no element
                    // otherwise (PLS-616: two columns wrap most lines on an iPad). The layout proposes each word its row's full height,
                    // chord row included, and the word stays at the bottom of it; a row with no chord has no chord row to cover. The
                    // ink frame stays on the text itself.
                    readAsText(chord: piece.chord, mark: piece.mark, text: piece.text, hasChords: hasChords, lit: lit == at) {
                        lyricText(piece.text, hasChords: hasChords).fixedSize(horizontal: false, vertical: true)
                            .inkFrame(at, reports: reportsInkFrames && piece.chord == nil)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            // The accessibility frame follows a view's content, not the empty room of its frame, so the whole frame is named.
                            .contentShape(.accessibility, Rectangle())
                    }
                    .inkWords(at, from: piece.word, reports: reportsInkFrames)
                }
            }
            if showNotes, let note = line.note { noteChip(note).padding(.leading, size * 0.6) }
        }
    }

    private func chordView(_ chord: String?, mark: ChordMarkKind? = nil, lit: Bool = false) -> some View {
        let name = chord.map(display.shown(for:))
        let chordName = chord.map(display.name(for:)) ?? ""
        // Bars, "N.C." and directions such as "(To Chorus)" share the chord row on imported sheets and have no diagram.
        let isChord = chord.flatMap(display.chord(for:)) != nil
        return Group {
            if let name, let onChordTap, isChord {
                Button {
                    onChordTap(chordName)
                } label: {
                    chordText(name, mark: mark, lit: lit)
                }.buttonStyle(.plain)
            } else {
                chordText(name ?? " ", mark: mark, lit: lit && name != nil)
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
        return Button {
            editing.onChord(target)
        } label: {
            chordText(name, mark: target.mark)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(PLColor.accentSoft.opacity(lit ? 1 : 0.6)))
                .overlay {
                    if lit || ghost {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(PLColor.accent, style: StrokeStyle(lineWidth: 1.5, dash: ghost && !lit ? [3, 3] : []))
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
        if index == start { return String(localized: "\(syllable), start of \(whole)") }
        if index == end { return String(localized: "\(syllable), end of \(whole)") }
        return String(localized: "\(syllable), in \(whole)")
    }

    /// A word in edit mode. Editing for everyone it is a button too, and while a chord is being moved it shows as a place to put it. To VoiceOver
    /// it is the word's text and the chord it is under ("Amazing, under G"), with its menu as an action; never a button, as a syllable is no
    /// target. A piece with no words, the place a chord stands alone, is nothing to VoiceOver.
    private func editWord(_ piece: ChartLinePiece, at anchor: InkAnchor, hasChords: Bool, spoken: String, _ editing: ChartEditing) -> some View {
        let word = ChartWordTarget(anchor: anchor, offset: piece.offset, text: piece.text, chord: piece.chord, mark: piece.mark)
        let moving = editing.moving != nil
        let label = piece.chord.map { String(localized: "\(spoken), under \(display.shown(for: $0))") } ?? spoken
        // The empty chord row above a word without a chord is part of its target, so a chord is added by tapping where it will stand.
        let reach = hasChords && piece.chord == nil ? size * 0.8 : 0
        return Button {
            editing.onWord(word)
        } label: {
            lyricText(piece.text, hasChords: hasChords).fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .bottom) {
                    if moving, !piece.text.trimmingCharacters(in: .whitespaces).isEmpty {
                        Rectangle().fill(PLColor.accent).frame(height: 2).padding(.trailing, piece.text.last?.isWhitespace == true ? size * 0.3 : 0)
                    }
                }
                .contentShape(ReachUp(by: reach))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHidden(word.word.isEmpty)
        .accessibilityAddTraits(.isStaticText).accessibilityRemoveTraits(.isButton)
        .accessibilityActions {
            Button(moving ? "Move the chord here" : "Add a chord") { editing.onWord(word) }
        }
    }

    private func lyricText(_ text: String, hasChords: Bool) -> some View {
        Text(text.isEmpty && hasChords ? " " : text).font(PLFont.sans(400, size, relativeTo: .body)).foregroundStyle(PLColor.lyric)
    }

    /// The hyphen in the gap of a word a chord splits (SplitWord), in the lyrics' font so it sits on their baseline, and in text-secondary so
    /// it reads as a join the chart drew, not a letter of the words. Its measure is the hyphen's own; the layout gives it the gap, where it
    /// stands centred, or no room, where the clip leaves nothing of it. A hyphen kept at its own width and clipped to no room would still stand
    /// half its width either side of its place, past the page's margin where a word breaks at its chord onto the next row. VoiceOver reads the
    /// word from its syllables, so it skips the hyphen.
    private var hyphen: some View {
        Text(verbatim: "-").font(PLFont.sans(400, size, relativeTo: .body)).foregroundStyle(PLColor.textSecondary).lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .accessibilityHidden(true)
    }

    private func readAsText(chord: String?, mark: ChordMarkKind? = nil, text: String, hasChords: Bool, lit: Bool = false, @ViewBuilder content: () -> some View)
        -> some View
    {
        content()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText(chord: chord, mark: mark, text: text, hasChords: hasChords, lit: lit))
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
    private func chordText(_ name: String, mark: ChordMarkKind? = nil, lit: Bool = false) -> some View {
        let struck = mark == .strike
        var swapped = mark == .added
        if case .play = mark { swapped = true }
        let weight = Int(DesignTokens.chart["chord-weight"]!)
        let text = PLFont.sansText(name, weight, size * DesignTokens.chart["chord-scale"]!, relativeTo: .body, typeSize: typeSize)
            .strikethrough(struck, color: PLColor.textTertiary)
            .underline(swapped, pattern: .dot, color: PLColor.chord)
            .foregroundStyle(lit ? PLColor.textOnAccent : struck ? PLColor.textTertiary : PLColor.chord)
            .opacity(mark == .hide ? 0.45 : 1)
        // The chord sounding while the click plays: on an accent pill that grows outward, so no word moves.
        return
            text
            .background { if lit { Capsule().fill(PLColor.accentFill).padding(.horizontal, -size * 0.3).padding(.vertical, -size * 0.1) } }
            .padding(.trailing, name == " " ? 0 : size * 0.35)
    }

    private func accessibilityText(chord: String?, mark: ChordMarkKind? = nil, text: String, hasChords: Bool, lit: Bool = false) -> String {
        let name = hasChords ? chord.map(display.shown(for:)) : nil
        let isChord = chord.flatMap(display.chord(for:)) != nil
        var chordPart = name.map { isChord ? String(localized: "chord \($0)") : $0 }
        if let part = chordPart {
            switch mark {
            case .strike: chordPart = String(localized: "\(part), struck through for you")
            case .hide: chordPart = String(localized: "\(part), hidden for you")
            case .play(let team):
                chordPart =
                    isBand
                    ? String(localized: "\(part) for you, the band plays \(display.shown(for: team))")
                    : String(localized: "\(part) for you, the team plays \(display.shown(for: team))")
            case .added: chordPart = String(localized: "\(part), added by you")
            case nil: break
            }
            if lit { chordPart = String(localized: "\(chordPart ?? ""), playing now") }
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
    /// The chord over the word, as the chart shows it, and this person's mark on it.
    var chord: String?
    var mark: ChordMarkKind?
    var word: String { text.trimmingCharacters(in: .whitespaces) }
}

/// What the chart does in edit mode: who hears of a tapped chord or word, which chord is lit, and whether words are targets too.
struct ChartEditing {
    /// The chord whose menu is open.
    var selected: InkAnchor?
    /// A chord on its way to another word.
    var moving: InkAnchor?
    var onChord: (ChartChordTarget) -> Void
    var onWord: (ChartWordTarget) -> Void
}

extension View {
    /// In a Debug build, logs where a column of sections is drawn at another height than the plan gives it: the fit and the drawing disagree.
    @ViewBuilder fileprivate func plannedHeightCheck(plan: ChartPlan?, column: [ChartSectionModel], size: CGFloat) -> some View {
        #if DEBUG
            if let plan {
                let report = { (drawn: CGFloat) in
                    let planned = plan.columnHeight(column, gap: size * ChartSpacing.section, lineGap: size * ChartSpacing.line)
                    guard abs(drawn - planned) > 0.5 else { return }
                    let message = "a column of \(column.count) sections is drawn \(drawn) pt tall, planned \(planned) pt at \(size) pt"
                    Logger(subsystem: "com.rojcarranza.praiselineup", category: "chart-plan").error("\(message, privacy: .public)")
                }
                onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: report)
            } else {
                self
            }
        #else
            self
        #endif
    }

    /// The height the plan gives a block of the chart; without a plan the block takes its own.
    @ViewBuilder fileprivate func planned(_ block: ChartHeadingBlock?) -> some View {
        if let block { frame(height: block.height, alignment: block.stacked ? .topLeading : .leading) } else { self }
    }

    /// Opens a typed note on a tap, and as an action for VoiceOver; leaves the view alone without one. With `reach` the tap spans the whole
    /// width the view is offered and reaches past its top and bottom edges, while the view lays out as it would without it.
    @ViewBuilder func noteTap(_ tap: ((Int, Int) -> Void)?, section: Int, line: Int, label: LocalizedStringKey, reach: NoteReach? = nil) -> some View {
        if let tap {
            Group {
                if let reach {
                    frame(maxWidth: .infinity, alignment: .leading).contentShape(ReachUp(by: reach.above, below: reach.below))
                } else {
                    contentShape(Rectangle())
                }
            }
            .onTapGesture { tap(section, line) }.accessibilityAction(named: Text(label)) { tap(section, line) }
        } else {
            self
        }
    }
}

/// How far a note's tap reaches over and under the view it is on.
struct NoteReach {
    var above: CGFloat
    var below: CGFloat
}

/// A tap area that reaches `by` above a view, over the chord row, and `below` under it.
struct ReachUp: Shape {
    var by: CGFloat
    var below: CGFloat = 0
    func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.minY - by, width: rect.width, height: rect.height + by + below)) }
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

/// The tag of a section name, in times the chart's text size (PLS-585); ChartFitter measures the same numbers.
enum SectionTag {
    static let textScale: CGFloat = 0.7
    static let tracking: CGFloat = 0.06
    static let padH: CGFloat = 0.5
    static let padV: CGFloat = 0.13
    static let radius: CGFloat = 0.3
    /// The gap between a tag and the repeat sign or word after it.
    static let rowGap: CGFloat = 0.4
}

extension SectionKind {
    /// The four colours of the tag: its block, its letters, and, for a part carried on, its soft fill and letters.
    struct Look {
        var solid: Color
        var glyph: Color
        var soft: Color
        var text: Color
    }

    /// Blue verse, violet pre-chorus, pink chorus, brown bridge, grey for the rest: the app's group colours.
    var look: Look {
        let group: GroupColor? =
            switch self {
            case .verse: .sky
            case .preChorus: .violet
            case .chorus: .berry
            case .bridge: .earth
            case .other: nil
            }
        guard let group else {
            return Look(solid: PLColor.textSecondary, glyph: GroupColor.sky.glyph, soft: PLColor.surfaceSunken, text: PLColor.textSecondary)
        }
        return Look(solid: group.solid, glyph: group.glyph, soft: group.soft, text: group.text)
    }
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
        return count.map { String(localized: "\(name) again ×\($0)") } ?? String(localized: "\(name) again")
    }

    /// The word after a repeat's sign, "again" or "again ×2"; the chart draws it and ChartFitter measures it.
    static func againWord(count: Int?) -> String {
        count.map { String(localized: "again ×\($0)") } ?? String(localized: "again")
    }

    /// The word after the tag of a section carried on from the column before; the chart draws it and ChartFitter measures it.
    static var continuedWord: String { String(localized: "continued") }
}

enum ChartColumns {
    /// Sections split as evenly as the design's reference did: the first column takes the extra one.
    static func evenSplit(count: Int, columns: Int) -> [[Int]] {
        guard columns > 1, count > 0 else { return [Array(0..<count)] }
        let per = Int((Double(count) / Double(columns)).rounded(.up))
        return stride(from: 0, to: count, by: max(per, 1)).map { Array($0..<min($0 + per, count)) }
    }
}

/// Where the chart stands, reported up to whoever draws ink over it.
struct ChartInkFrames {
    /// Each chord-and-syllable piece. A segment cut over several rows keeps the first frame reported (its chord, then its first word).
    var pieces: [InkAnchor: Anchor<CGRect>] = [:]
    /// Each text the chart draws in one go, with the words it holds: the words of a piece stand on other rows than its chord in some layouts.
    var texts: [WordsFrame] = []
    /// The size the lyrics' letters are drawn at, in points.
    var letters: CGFloat = 0

    struct WordsFrame {
        var anchor: InkAnchor
        /// Which word of the anchor's piece the first one is.
        var firstWord: Int
        /// Where each word starts across the frame; the last one ends with it.
        var starts: [CGFloat]
        var chordWidth: CGFloat
        var isBar: Bool
        /// The text with the chord row over it, or a bar's box.
        var bounds: Anchor<CGRect>
    }

    func pieces(in geo: GeometryProxy) -> InkFrames { pieces.mapValues { geo[$0] } }

    func words(in geo: GeometryProxy) -> InkWords {
        var words = InkWords(letters: letters)
        for text in texts {
            let bounds = geo[text.bounds]
            for (i, start) in text.starts.enumerated() {
                let end = text.starts.indices.contains(i + 1) ? text.starts[i + 1] : bounds.width
                words.frames[InkPlace(anchor: text.anchor, word: text.firstWord + i)] = InkWords.Frame(
                    room: CGRect(x: bounds.minX + start, y: bounds.minY, width: max(end - start, 0), height: bounds.height),
                    chordWidth: i == 0 ? text.chordWidth : 0, isBar: text.isBar)
            }
        }
        return words
    }
}

struct InkFramesKey: PreferenceKey {
    static let defaultValue = ChartInkFrames()
    static func reduce(value: inout ChartInkFrames, nextValue: () -> ChartInkFrames) {
        let next = nextValue()
        value.pieces.merge(next.pieces) { first, _ in first }
        value.texts += next.texts
        value.letters = max(value.letters, next.letters)
    }
}

extension View {
    @ViewBuilder func inkFrame(_ anchor: InkAnchor, reports: Bool) -> some View {
        if reports { transformAnchorPreference(key: InkFramesKey.self, value: .bounds) { $0.pieces[anchor] = $1 } } else { self }
    }

    /// Reports the words in this view, or the bar it is, beside the piece's own frame from inside it. Without a plan nothing says how wide the chord is, and
    /// nothing is drawn on the chart then: it is being edited, or its plan comes with the next render.
    @ViewBuilder fileprivate func inkWords(
        _ anchor: InkAnchor, from firstWord: Int, starts: [CGFloat] = [0], chordWidth: CGFloat = 0, bar: Bool = false, reports: Bool
    ) -> some View {
        if reports {
            transformAnchorPreference(key: InkFramesKey.self, value: .bounds) { frames, bounds in
                frames.texts.append(
                    ChartInkFrames.WordsFrame(anchor: anchor, firstWord: firstWord, starts: starts, chordWidth: chordWidth, isBar: bar, bounds: bounds))
            }
        } else {
            self
        }
    }

    @ViewBuilder fileprivate func inkLetters(_ letters: CGFloat, reports: Bool) -> some View {
        if reports { transformPreference(InkFramesKey.self) { $0.letters = letters } } else { self }
    }
}
