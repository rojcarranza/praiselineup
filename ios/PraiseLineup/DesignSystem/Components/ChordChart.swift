import SwiftUI

// MARK: Chord chart

/// Draws a parsed ChordPro chart (ChordKit) at one text size, in one to three columns, with every chord spelled by `display`.
/// A line too long for one row folds under itself between words, with every chord staying over its syllable (PLChartLineLayout).
struct PLChordChart: View {
    var sections: [ChartSectionModel]
    var display: ChordDisplay = .identity
    var lyricsOnly = false
    var showNotes = true
    var size: CGFloat = DesignTokens.chart["chart-size"]!
    var columns = 1
    /// The sections of each column, from ChartFitter; nil splits `sections` evenly over `columns`.
    var columnsContent: [[ChartSectionModel]]?
    /// How the fit draws each line at this size in these columns (ChartLayout.lineRows): true on one row, false wrapped between words. A line
    /// it leaves out is measured here with ViewThatFits, which keeps both drawings of a line that wraps: on an iPhone's stage page of wrapped
    /// lines that held 8 MB more than drawing each line one way.
    var lineRows: [ChartLineModel: Bool] = [:]
    var credits: [String] = []
    /// Drawn under the credits in the last column (the Mark ready row), so it takes the room the shorter column has left.
    var footer: AnyView?
    var onChordTap: ((String) -> Void)?
    /// A tap on a line or a section's heading, with the section (counted before repeats are folded away) and the line, `LineNote.heading` for the
    /// heading: the song page opens a typed note there. nil leaves the chart without it.
    var onNoteTap: ((_ section: Int, _ line: Int) -> Void)?
    /// How many beats a bar row without bar lines is cut at: the song's time signature.
    var beatsPerBar = 4
    /// Report where every chord-and-syllable piece stands (InkFramesKey), for the ink drawn on the chart to attach to.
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let cols = columnsContent ?? ChartColumns.evenSplit(count: sections.count, columns: max(1, columns)).map { $0.map { sections[$0] } }
        VStack(alignment: .leading, spacing: 0) {
            PLChartColumnsLayout(spacing: size * 2.2) {
                ForEach(Array(cols.enumerated()), id: \.offset) { index, col in
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: size * ChartSpacing.section) {
                            ForEach(Array(col.enumerated()), id: \.offset) { i, section in sectionView(section, first: i == 0) }
                        }
                        // The credits and Mark ready stand under the last column, the one the sections fill last (ChartFitter leaves it the room).
                        if index == cols.count - 1 {
                            if !credits.isEmpty {
                                VStack(alignment: .leading, spacing: 2) { ForEach(credits, id: \.self) { Text($0).plText(.caption, color: PLColor.textTertiary) } }
                                    .padding(.top, PLSpace.s4)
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

    /// `first`: the section heads its column, so nothing of the chart stands above it.
    private func sectionView(_ s: ChartSectionModel, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
            if s.label != nil || (showNotes && s.note != nil) {
                // A name never wraps; where the tag and its note do not fit one row, the note stands under the tag.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PLSpace.s4) {
                        if let label = s.label { tag(label).accessibilityAddTraits(.isHeader).accessibilityIdentifier("chart-section-name") }
                        if showNotes, let note = s.note { noteChip(note).lineLimit(1).fixedSize() }
                    }
                    VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
                        if let label = s.label { tag(label).accessibilityAddTraits(.isHeader).accessibilityIdentifier("chart-section-name") }
                        if showNotes, let note = s.note { noteChip(note) }
                    }
                }
                // The heading's words stand about a text size tall, so its tap also spans the column and the gaps over and under it, which
                // no other target takes: the gap after the section above (none over a column's first section, whose room above belongs to
                // the page) and the gap over its first line. The chart lays out as before.
                .noteTap(headingTap(s.origin), section: s.origin, line: LineNote.heading, label: headingLabel(s),
                         reach: NoteReach(above: first ? 0 : size * ChartSpacing.section, below: size * ChartSpacing.line))
            }
            if s.label == nil, let carried = s.continues {
                // A section the fit split carries its name on, paler, at the top of the next column or page.
                tagRow(carried, continued: true) {
                    Text(ChartSectionModel.continuedWord).font(PLFont.sans(600, size * 0.85, relativeTo: .body)).foregroundStyle(PLColor.textSecondary).lineLimit(1).fixedSize()
                }
                .accessibilityElement(children: .combine).accessibilityLabel(String(localized: "\(carried), continued")).accessibilityIdentifier("chart-continued")
            }
            if let again = s.repeatOf {
                tagRow(ChartSectionModel.withoutCount(again)) {
                    PLIcon(name: "repeat-2", size: size * 0.8, color: PLColor.textSecondary)
                    Text(ChartSectionModel.againWord(count: s.repeatCount)).font(PLFont.sans(600, size * 0.85, relativeTo: .body)).foregroundStyle(PLColor.textSecondary).lineLimit(1).fixedSize()
                }
                .accessibilityElement(children: .combine).accessibilityLabel(ChartSectionModel.againText(again, count: s.repeatCount)).accessibilityIdentifier("chart-repeat")
            } else {
                ForEach(Array(s.lines.enumerated()), id: \.offset) { i, line in
                    lineView(line, at: InkAnchor(section: s.origin, line: s.lineOffset + i, segment: 0))
                        .noteTap(onNoteTap, section: s.origin, line: s.lineOffset + i, label: "Add a note to this line")
                }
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

    /// A tag with its words after it (a repeat's sign and "again", or "continued"), on one row, or the words under the tag where the column
    /// is too narrow for both. The gaps grow with the text size.
    private func tagRow<Words: View>(_ label: String, continued: Bool = false, @ViewBuilder words: () -> Words) -> some View {
        let words = words()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: size * SectionTag.rowGap) { tag(label, continued: continued); words }
            VStack(alignment: .leading, spacing: size * ChartSpacing.line) {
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
            if !lyricsOnly { barRowView(row, at: anchor).inkFrame(anchor, reports: reportsInkFrames) }
        } else {
            textLineView(line, at: anchor)
        }
    }

    private func barRowView(_ row: BarRow, at anchor: InkAnchor) -> some View {
        // Each struck chord's number in the row, in the order ChordTimeline counts them.
        var struck = 0
        let numbers: [[Int?]] = row.bars.map { bar in BarRow.cells(of: bar).map { cell in
            guard cell != nil else { return nil }
            defer { struck += 1 }
            return struck
        } }
        return PLFlowLayout(alignment: .center, spacing: size * BarGrid.gap, lineSpacing: size * BarGrid.gap) {
            ForEach(Array(row.bars.enumerated()), id: \.offset) { barIndex, bar in
                HStack(spacing: size * BarGrid.cellGap) {
                    ForEach(Array(BarRow.cells(of: bar).enumerated()), id: \.offset) { cellIndex, cell in
                        if let cell { chordView(cell, lit: numbers[barIndex][cellIndex].map { lit == anchor.segment($0) } ?? false) } else { Text("–").font(PLFont.sans(600, size * 0.92, relativeTo: .body)).foregroundStyle(PLColor.textTertiary) }
                    }
                }
                .padding(.horizontal, size * BarGrid.padH).padding(.vertical, size * BarGrid.padV)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(PLColor.borderStrong, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(BarRow.cells(of: bar).map { $0.map { String(localized: "chord \(display.shown(for: $0))") } ?? String(localized: "held") }.joined(separator: ", "))
            }
            if let extra = row.extra { Text(extra).font(PLFont.sans(600, size * 0.8, relativeTo: .body)).foregroundStyle(PLColor.textSecondary) }
        }
        .padding(.bottom, size * ChartSpacing.underChord)
    }

    @ViewBuilder private func textLineView(_ line: ChartLineModel, at anchor: InkAnchor) -> some View {
        let hasChords = !lyricsOnly && line.hasChords
        if editing != nil || !line.added.isEmpty {
            // Editing, the line is always word by word, so every word is a place a chord can go. A chord this person added stands inside a
            // segment, which only the word by word drawing can place (PLS-171).
            wrappedLine(line, hasChords: hasChords, at: anchor)
                .padding(.bottom, size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric))
        } else {
            Group {
                switch lineRows[line] {
                case true?: oneRowLine(line, hasChords: hasChords, at: anchor)
                case false?: wrappedLine(line, hasChords: hasChords, at: anchor)
                case nil:
                    ViewThatFits(in: .horizontal) {
                        oneRowLine(line, hasChords: hasChords, at: anchor)
                        // Too long for one row: the same line word by word, which can break between words.
                        wrappedLine(line, hasChords: hasChords, at: anchor)
                    }
                }
            }
            .padding(.bottom, size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric))
        }
    }

    /// The line on one row, each segment whole under its chord. A syllable a hyphen joins to the rest of its word stands with the
    /// segments up to it, the chords over nothing between them included, and the hyphen in their gap (PLSplitWordLayout).
    private func oneRowLine(_ line: ChartLineModel, hasChords: Bool, at anchor: InkAnchor) -> some View {
        let next = hasChords ? SplitWord.nextSyllable(line.segments.map(\.text)) : line.segments.map { _ in nil }
        return PLFlowLayout(alignment: .bottom, spacing: 0) {
            ForEach(SplitWord.runs(next), id: \.lowerBound) { run in
                if next[run.lowerBound] != nil {
                    PLSplitWordLayout {
                        ForEach(run, id: \.self) { segment(line, $0, hasChords: hasChords, at: anchor) }
                        hyphen
                    }
                } else {
                    segment(line, run.lowerBound, hasChords: hasChords, at: anchor)
                }
            }
            if showNotes, let note = line.note { noteChip(note).padding(.leading, size * 0.6) }
        }
    }

    private func segment(_ line: ChartLineModel, _ index: Int, hasChords: Bool, at anchor: InkAnchor) -> some View {
        let seg = line.segments[index]
        return readAsText(chord: seg.chord, mark: seg.mark, text: seg.text, hasChords: hasChords, lit: lit == anchor.segment(index)) {
            PLChartSegmentLayout(hasChord: hasChords) {
                if hasChords { chordView(seg.chord, mark: seg.mark, lit: lit == anchor.segment(index)) }
                lyricText(seg.text, hasChords: hasChords)
            }
            .fixedSize()
        }
        .inkFrame(anchor.segment(index), reports: reportsInkFrames)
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
                        chordView(chord, mark: piece.mark, lit: lit == at).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true).inkFrame(at, reports: reportsInkFrames)
                    }
                }
                if joins[index] { hyphen }
                if let editing {
                    editWord(piece, at: at, hasChords: hasChords, spoken: Self.spokenWord(pieces, at: index), editing)
                        .inkFrame(at, reports: reportsInkFrames && piece.chord == nil)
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
                Button { onChordTap(chordName) } label: { chordText(name, mark: mark, lit: lit) }.buttonStyle(.plain)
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
        return Button { editing.onChord(target) } label: {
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
        return Button { editing.onWord(word) } label: {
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
    /// stands centred, or no room, where it is nothing at all. A hyphen kept at its own width and clipped to no room would still stand half
    /// its width either side of its place, past the page's margin where a word breaks at its chord onto the next row. VoiceOver reads the
    /// word from its syllables, so it skips the hyphen.
    private var hyphen: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: "-").font(PLFont.sans(400, size, relativeTo: .body)).foregroundStyle(PLColor.textSecondary).fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Color.clear.frame(width: 0, height: 0)
        }
        .accessibilityHidden(true)
    }

    private func readAsText(chord: String?, mark: ChordMarkKind? = nil, text: String, hasChords: Bool, lit: Bool = false, @ViewBuilder content: () -> some View) -> some View {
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
        return text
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
            case .play(let team): chordPart = String(localized: "\(part) for you, the team plays \(display.shown(for: team))")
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
    struct Look { var solid: Color; var glyph: Color; var soft: Color; var text: Color }

    /// Blue verse, violet pre-chorus, pink chorus, brown bridge, grey for the rest: the app's group colours.
    var look: Look {
        let group: GroupColor? = switch self { case .verse: .sky; case .preChorus: .violet; case .chorus: .berry; case .bridge: .earth; case .other: nil }
        guard let group else { return Look(solid: PLColor.textSecondary, glyph: GroupColor.sky.glyph, soft: PLColor.surfaceSunken, text: PLColor.textSecondary) }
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
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (share + spacing), y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: share, height: proposal.height))
        }
    }

    private func gaps(_ count: Int) -> CGFloat { spacing * CGFloat(max(count - 1, 0)) }

    private func columnWidth(_ width: CGFloat, count: Int) -> CGFloat { max((width - gaps(count)) / CGFloat(max(count, 1)), 0) }
}

/// Wraps its children onto new lines, aligning each line to its bottom edge (so chords sit above their syllable).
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
        /// The width of the hyphen that joins this piece to the syllable before it where a chord leaves a gap between them (SplitWord);
        /// 0 where no hyphen can join them.
        var hyphen: CGFloat = 0
        /// A chord over nothing inside a word (spir[C][G]it): the gap of the hyphen after it starts at the syllable before it.
        var blank = false
        /// How much narrower than the chart draws it the gap before this piece may measure. At 3x ChartFitter rounds every width up to a whole
        /// point, so its gap can read up to a point narrower than the chart's (below 3x it measures SwiftUI's pixel widths and passes 0); within that it gives the hyphen's room too, so it never
        /// measures a line narrower than the chart draws it. The chart's own layout measures exactly and passes 0.
        var hyphenSlack: CGFloat = 0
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
            if let from = wordsEnd, let room = SplitWord.hyphenRoom(gap: start - from, hyphen: item.hyphen, slack: item.hyphenSlack) {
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
        var row = 0, current = Row()
        for word in words(items) {
            if !current.isEmpty, current.right(after: word) > width { row += 1; current = Row() }
            for item in word {
                if !current.isEmpty, current.right(after: CollectionOfOne(item)) > width { row += 1; current = Row() }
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
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.maxY), anchor: .bottomLeading,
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
        var y: CGFloat = 0, maxWidth: CGFloat = 0
        var start = 0
        while start < placed.count {
            let row = start..<(placed[start...].firstIndex { $0.row != placed[start].row } ?? placed.count)
            let chordHeight = row.compactMap { parts[$0].chord.map { sizes[$0].height } }.max() ?? 0
            let lyricHeight = row.map { sizes[parts[$0].lyric].height }.max() ?? 0
            for i in row {
                let x = placed[i].x, lyric = parts[i].lyric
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
    /// hyphen stands, because nothing joins the two (`hyphen` 0) or the gap is too narrow to part them. `slack` counts a gap that narrow
    /// as wide enough (ChartLineWrap.Item.hyphenSlack).
    static func hyphenRoom(gap: CGFloat, hyphen: CGFloat, slack: CGFloat = 0) -> CGFloat? {
        guard hyphen > 0, gap + slack >= hyphen * least else { return nil }
        return max(gap, hyphen * room)
    }
}

/// One segment of a line drawn on one row: its chord, when the line shows chords, over its words, the segment as wide as the wider. It
/// tells PLSplitWordLayout where its words end, as its `splitWordEnd` guide.
struct PLChartSegmentLayout: Layout {
    var hasChord: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (chord, words) = sizes(subviews)
        return CGSize(width: max(chord.width, words.width), height: chord.height + words.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (chord, words) = sizes(subviews)
        if hasChord { subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(chord)) }
        subviews[hasChord ? 1 : 0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + chord.height), proposal: ProposedViewSize(words))
    }

    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guide == .splitWordEnd ? bounds.minX + sizes(subviews).words.width : nil
    }

    private func sizes(_ subviews: Subviews) -> (chord: CGSize, words: CGSize) {
        (hasChord ? subviews[0].sizeThatFits(.unspecified) : .zero, subviews[hasChord ? 1 : 0].sizeThatFits(.unspecified))
    }
}

extension HorizontalAlignment {
    private enum SplitWordEnd: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width }
    }

    /// Where a one-row segment's words end (PLChartSegmentLayout).
    static let splitWordEnd = HorizontalAlignment(SplitWordEnd.self)
}

/// A syllable a hyphen joins to the rest of its word on a one-row line (SplitWord.nextSyllable): its segment, the segments of any chords
/// over nothing after it, side by side on their bottom edge, and last the hyphen. The gap runs from the end of the syllable's words to the
/// end of the last segment, the rest of the word's place; the hyphen stands centred in it, widened to the hyphen's room where the gap is
/// narrower, or, where the gap is too narrow for one, is given no room, which hides it.
struct PLSplitWordLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        guard let hyphen = subviews.last, let syllable = subviews.first, subviews.count > 1 else { return (.zero, []) }
        let segments = subviews.dropLast().map { $0.sizeThatFits(.unspecified) }
        let height = segments.map(\.height).max() ?? 0
        var frames: [CGRect] = []
        var x: CGFloat = 0
        for size in segments {
            frames.append(CGRect(origin: CGPoint(x: x, y: height - size.height), size: size))
            x += size.width
        }
        let wordsEnd = syllable.dimensions(in: .unspecified)[.splitWordEnd]
        let mark = hyphen.sizeThatFits(.unspecified)
        guard let room = SplitWord.hyphenRoom(gap: x - wordsEnd, hyphen: mark.width) else {
            frames.append(CGRect(x: wordsEnd, y: height, width: 0, height: 0))
            return (CGSize(width: x, height: height), frames)
        }
        // On the lyrics' bottom edge, as tall as a lyric of its font, so it stands on their baseline.
        frames.append(CGRect(x: wordsEnd, y: height - mark.height, width: room, height: mark.height))
        return (CGSize(width: max(x, wordsEnd + room), height: height), frames)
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
