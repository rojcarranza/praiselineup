import ChordKit
import CoreText
import SwiftUI
import UIKit

/// How a chart is shown: one text size, sections laid into columns, and pages when even the smallest size overflows.
struct ChartLayout: Equatable {
    var size: CGFloat
    /// pages[page][column] = the sections (split where a section was taller than a column).
    var pages: [[[ChartSectionModel]]]
    /// Where everything of the chart stands at this size in these columns; the chart draws it and decides nothing.
    var plan = ChartPlan()
    var columns: Int { pages.first?.count ?? 1 }
    var isPaged: Bool { pages.count > 1 }
    var fitsOnePage: Bool { pages.count <= 1 }
    /// The first page's second column and every one after it hold nothing, so a second column only narrows the first.
    var leavesLaterColumnsEmpty: Bool { pages.first.map { $0.count > 1 && $0.dropFirst().allSatisfy(\.isEmpty) } ?? false }
}

/// Fit to screen (tech spec 9, PRD 6.1 C): the largest size from `smallest` to `largest` whose chart fits the area, never below
/// the smallest size; when even that overflows, the chart is split into pages at the smallest size. Measures text with the same
/// faces and Dynamic Type scaling the chart draws with, so the answer matches what SwiftUI lays out.
struct ChartFitter {
    var sections: [ChartSectionModel]
    var display: ChordDisplay
    var lyricsOnly = false
    var showNotes = true
    var credits: [String] = []
    var traits: UITraitCollection = .current
    var beatsPerBar = 4
    /// The screen's scale; the fit measures text as SwiftUI lays it out on that screen, on its pixels. 0, as a test names only a text size, is 3x.
    /// It stays out of `traits`, from which the fit's fonts are scaled: UIFontMetrics given a scale rounds a size to its pixels (25.5 pt at 2x, 25.33 at 3x).
    var displayScale: CGFloat = 0

    static let largestSize: CGFloat = 30
    /// The largest size Fit to screen enlarges a short song to on an iPhone: the app's normal chart size. Long songs still shrink below it.
    static let iphoneFitLimit: CGFloat = 18
    /// A column under this share of its height is mostly empty: the section after it is split into it rather than moved whole.
    static let mostlyEmpty: CGFloat = 1.0 / 3
    /// Auto takes one column where two would make each narrower than this many text sizes (PLS-585).
    static let minColumnSizes: CGFloat = 7

    /// `columns` 0 means auto: two columns (three where the area is 900 pt wide or more and they give larger text), except in the three cases `layout` names.
    /// `tail` is what must follow the last section in its last column (the Mark ready row); the credits are measured here.
    /// With `linesStayWhole` a third column is used only at a size where every chord line still fits one row of it (it would wrap a chord onto its own row otherwise).
    /// `pageInset` is the room each page leaves under its lines for the page dots. With `shortPagesScroll`, a chart that would page onto a page too
    /// short for what it holds scrolls at the smallest size instead, as Fit off lays it out (`pagesHold`).
    func layout(
        in area: CGSize, smallest: CGFloat, columns: Int, fit: Bool, fixedSize: CGFloat? = nil, tail: CGFloat = 0, pageInset: CGFloat = 0,
        maxColumns: Int = 2, linesStayWhole: Bool = false, largest: CGFloat = ChartFitter.largestSize, shortPagesScroll: Bool = false
    ) -> ChartLayout {
        var chosen = sizedLayout(
            in: area, smallest: smallest, columns: columns, fit: fit, fixedSize: fixedSize, tail: tail, pageInset: pageInset,
            maxColumns: maxColumns, linesStayWhole: linesStayWhole, largest: largest)
        if shortPagesScroll, chosen.isPaged, !pagesHold(chosen, in: CGSize(width: area.width, height: area.height - pageInset), tail: tail) {
            chosen = sizedLayout(
                in: area, smallest: smallest, columns: columns, fit: false, fixedSize: smallest, tail: tail, pageInset: pageInset,
                maxColumns: maxColumns, linesStayWhole: linesStayWhole, largest: largest)
        }
        // A page's columns are as wide as its own count of columns leaves them (the last page may hold fewer than the others), so each page
        // is planned at its own width and the credits at the last page's.
        var plan = ChartPlan()
        for columns in chosen.pages.isEmpty ? [[]] : chosen.pages {
            let planned = self.plan(of: Array(columns.joined()), size: chosen.size, width: columnWidth(chosen.size, count: max(columns.count, 1), in: area))
            plan.headings.merge(planned.headings) { $1 }
            plan.lines.merge(planned.lines) { $1 }
            plan.creditsHeight = planned.creditsHeight
            plan.credits = planned.credits
            plan.inputs = planned.inputs
        }
        chosen.plan = plan
        return chosen
    }

    /// Every page of a paged `layout` holds what it draws in `area`: its tallest column and, on the last page, the credits and `tail` too.
    /// Packing keeps to a page's height with one exception: a column's first line goes in even when it alone is taller than the column. At
    /// Accessibility XXXL on an iPhone the song's title and details above the pages take two lines each, a line wraps into three rows under its
    /// chords, and that line with its section's name is taller than the page: drawn there, it runs on under the page dots (#1047).
    func pagesHold(_ layout: ChartLayout, in area: CGSize, tail: CGFloat) -> Bool {
        layout.pages.indices.allSatisfy { i in
            let last = i == layout.pages.count - 1
            // Packing adds up the same heights against the last column's shorter room, so a page filled to the point can differ in the last digits.
            return pageHeight(layout.pages[i], size: layout.size, in: area, tail: last ? tail : 0, credits: last) <= area.height + 0.01
        }
    }

    private func sizedLayout(
        in area: CGSize, smallest: CGFloat, columns: Int, fit: Bool, fixedSize: CGFloat?, tail: CGFloat, pageInset: CGFloat, maxColumns: Int,
        linesStayWhole: Bool, largest: CGFloat
    ) -> ChartLayout {
        let cap = max(maxColumns, 1)
        let options = [min(max(columns, 1), cap)]
        if !fit || fixedSize != nil {
            let cols = options[0]
            let size = largestWholeSize(from: fixedSize ?? smallest, smallest: smallest, columns: cols, in: area)
            return ChartLayout(size: size, pages: pages(size: size, count: cols, in: area, tail: 0, limitPages: 1))
        }
        func solve(_ options: [Int]) -> ChartLayout {
            var best: (size: CGFloat, cols: Int)?
            for cols in options {
                // A chart that does not fit at the smallest size fits at no larger one, so one check ends what was 17 failed tries.
                guard fits(size: smallest, columns: cols, in: area, tail: tail, linesStayWhole: linesStayWhole) else { continue }
                var size = max(min(largest, Self.largestSize), smallest)  // the smallest size wins over a limit below it
                while size >= smallest {
                    if fits(size: size, columns: cols, in: area, tail: tail, linesStayWhole: linesStayWhole) { break }
                    size -= 1
                }
                if size >= smallest, best == nil || size > best!.size { best = (size, cols) }
            }
            if let best { return ChartLayout(size: best.size, pages: pages(size: best.size, count: best.cols, in: area, tail: tail)) }
            let cols = options.last ?? 1
            return ChartLayout(
                size: smallest, pages: pages(size: smallest, count: cols, in: CGSize(width: area.width, height: area.height - pageInset), tail: tail))
        }
        // Auto is two columns on every screen (PLS-585), three on a wide one where they give larger text, unless a word would break at
        // the smallest size or a column would be narrower than `minColumnSizes` text sizes, one column needs fewer pages, or the
        // second column would stay empty.
        guard columns == 0, cap >= 2 else { return solve(options) }
        let twoWidth = columnWidth(smallest, count: 2, in: area)
        guard twoWidth >= scaled(smallest, .body) * Self.minColumnSizes, keepsWordsWhole(size: smallest, columns: 2, in: area) else { return solve([1]) }
        let many = solve(Array(2...(area.width >= 900 ? cap : 2)))
        // One page is the fewest there is, so one column is tried only when the columns page or leave one of them empty.
        if many.pages.count == 1, !many.leavesLaterColumnsEmpty { return many }
        let one = solve([1])
        return one.pages.count < many.pages.count || many.leavesLaterColumnsEmpty ? one : many
    }

    func fits(size: CGFloat, columns: Int, in area: CGSize, tail: CGFloat = 0, linesStayWhole: Bool = false) -> Bool {
        let width = columnWidth(size, count: columns, in: area)
        return pages(size: size, count: columns, in: area, tail: tail).count <= 1 && keepsWordsWhole(size: size, width: width)
            && (!linesStayWhole || columns < 3 || keepsLinesOnOneRow(size: size, width: width))
    }

    /// Every line of chords and words fits one row of the column, so no chord is left alone on a row of its own.
    func keepsLinesOnOneRow(size: CGFloat, width: CGFloat) -> Bool {
        sections.allSatisfy { section in
            section.repeatOf != nil
                || section.lines.allSatisfy { line in
                    let hasChords = !lyricsOnly && line.hasChords
                    return BarRow(line, beatsPerBar: beatsPerBar) != nil || oneRowWidth(line, size: size, hasChords: hasChords) <= width
                }
        }
    }

    /// Whether `line` is drawn on one row as whole segments in a column `width` wide: where its one-row drawing is no wider than the column.
    /// A line with a chord this person added is always drawn word by word, which is where such a chord stands (PLS-171).
    func drawsOnOneRow(_ line: ChartLineModel, size: CGFloat, width: CGFloat) -> Bool {
        line.added.isEmpty && oneRowWidth(line, size: size, hasChords: !lyricsOnly && line.hasChords) <= width + 0.001
    }

    /// The plan of every line and heading of `sections` at `size` in columns `width` wide, and of the credits.
    func plan(of sections: [ChartSectionModel], size: CGFloat, width: CGFloat) -> ChartPlan {
        var plan = ChartPlan()
        for section in sections {
            plan.headings[ChartPlan.headingKey(section)] = headingPlan(section, size: size, width: width)
            guard section.repeatOf == nil else { continue }
            for line in section.lines where plan.lines[line] == nil { plan.lines[line] = linePlan(line, size: size, width: width) }
        }
        plan.creditsHeight = creditsHeight(width: width)
        plan.credits = creditPlans(width: width)
        plan.inputs = ChartPlan.Inputs(lyricsOnly: lyricsOnly, showNotes: showNotes, beatsPerBar: beatsPerBar, display: display, size: size)
        return plan
    }

    /// The largest size from `size` down that keeps every word narrower than its column, never below `smallest`. A size a person set
    /// stops here too: a word wider than the column would break, and at the smallest size it still does (PREB-55).
    func largestWholeSize(from size: CGFloat, smallest: CGFloat, columns: Int, in area: CGSize) -> CGFloat {
        var size = size
        let count = max(columns, 1)
        while size > smallest, !keepsWordsWhole(size: size, width: columnWidth(size, count: count, in: area)) { size -= 1 }
        return size
    }

    /// No word would break in `columns` columns of `area` at `size`.
    func keepsWordsWhole(size: CGFloat, columns: Int, in area: CGSize) -> Bool {
        keepsWordsWhole(size: size, width: columnWidth(size, count: columns, in: area))
    }

    /// A word wider than its column would have to break, so a size that makes one does not fit (PREB-43).
    private func keepsWordsWhole(size: CGFloat, width: CGFloat) -> Bool {
        sections.allSatisfy { section in
            // A section's tag never wraps (PLS-585), so a name wider than the column is a word that would break.
            let tags = [section.label, section.repeatOf.map(ChartSectionModel.withoutCount)].compactMap { $0 }
            return tags.allSatisfy { tagWidth($0, size) <= width }
                && section.lines.allSatisfy { line in
                    let hasChords = !lyricsOnly && line.hasChords
                    return ChartLineWrap.keepsWordsWhole(wrapItems(line.pieces(showingChords: hasChords), size: size, hasChords: hasChords), in: width)
                }
        }
    }

    // MARK: Packing

    func columnWidth(_ size: CGFloat, count: Int, in area: CGSize) -> CGFloat {
        (area.width - CGFloat(count - 1) * size * 2.2) / CGFloat(count)
    }

    /// Sections packed into pages of `count` columns of the area's height, in order, each section whole unless it is taller than a column.
    /// The credits and `tail` are drawn under the last column of the last page, which leaves them room, or on a page of their own where that
    /// page cannot hold them. With `limitPages` 1 everything goes into one page and the last column simply overflows (scrolling).
    func pages(size: CGFloat, count: Int, in area: CGSize, tail: CGFloat = 0, limitPages: Int = .max) -> [[[ChartSectionModel]]] {
        let width = columnWidth(size, count: count, in: area)
        let columnHeight = area.height
        if limitPages <= 1 {
            var rest = sections
            return [packPage(&rest, height: columnHeight, lastHeight: columnHeight, count: count, width: width, size: size, overflow: true)]
        }
        func holdsFooter(_ page: [[ChartSectionModel]]) -> Bool {
            pageHeight(page, size: size, in: area, tail: tail, credits: true) <= columnHeight + 0.01
        }
        // The credits and the tail stand under the last column, which the sections fill last, so it is the shorter one.
        let footer = creditsHeight(width: width) + tail
        let pages = packPages(size: size, count: count, width: width, height: columnHeight, lastHeight: columnHeight - footer)
        guard footer > 0, let last = pages.last, !holdsFooter(last) else { return pages }
        // A column's first line goes in even where it is taller than the room left above the credits. At the largest text sizes on an iPhone
        // the credits take half a page, and drawn under that line they would run on under the page dots (#1047): they take a page of their own.
        let full = packPages(size: size, count: count, width: width, height: columnHeight, lastHeight: columnHeight)
        if let end = full.last, holdsFooter(end) { return full }
        return full + [[[]]]
    }

    private func packPages(
        size: CGFloat, count: Int, width: CGFloat, height columnHeight: CGFloat, lastHeight lastColumnHeight: CGFloat
    ) -> [[[ChartSectionModel]]] {
        var rest = sections
        var pages: [[[ChartSectionModel]]] = []
        repeat {
            var afterLast = rest
            let last = packPage(&afterLast, height: columnHeight, lastHeight: lastColumnHeight, count: count, width: width, size: size, overflow: false)
            if afterLast.isEmpty {
                pages.append(last)
                break
            }
            var afterFull = rest
            var full = packPage(&afterFull, height: columnHeight, lastHeight: columnHeight, count: count, width: width, size: size, overflow: false)
            if afterFull.isEmpty {
                // A full page that takes everything leaves no room under it for the credits and the tail: its last section
                // goes on to the next page, or, when it holds only one, the page keeps that room and the rest carries over.
                if full.reduce(0, { $0 + $1.count }) > 1, let column = full.lastIndex(where: { !$0.isEmpty }) {
                    afterFull.insert(full[column].removeLast(), at: 0)
                    pages.append(full)
                    rest = afterFull
                } else {
                    pages.append(last)
                    rest = afterLast
                }
            } else {
                pages.append(full)
                rest = afterFull
            }
        } while !rest.isEmpty
        return pages
    }

    /// The credit lines at the width of the column they stand under, a long one broken into rows as Core Text breaks it. `plText` sets a wrapped
    /// credit's rows apart by the style's line height less the face's own, scaled with the body text: 4 pt a row at Accessibility XXL. The
    /// chart places each row itself at that pitch, so SwiftUI's own rounding of the spacing, which on a 2x screen differs from the exact pitch by
    /// up to a pixel a row, does not decide the height.
    func creditPlans(width: CGFloat) -> [ChartCreditPlan] {
        let style = PLText.caption.token
        let face = font(PLFont.faceName(family: style.family, weight: style.weight), style.size, .caption1)
        let rowGap = max(0, (style.lineHeight - style.size * 1.2) * scaled(1, .body))
        return credits.map { credit in
            let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: credit, attributes: [.font: face]))
            let text = credit as NSString
            var rows: [String] = []
            var start = 0
            while start < text.length {
                let count = max(CTTypesetterSuggestLineBreak(typesetter, start, Double(max(width, 1))), 1)
                rows.append(text.substring(with: NSRange(location: start, length: count)).trimmingCharacters(in: .whitespaces))
                start += count
            }
            return ChartCreditPlan(
                text: credit, rows: rows.isEmpty ? [credit] : rows, rowHeight: onPixels(face.lineHeight), pitch: onPixels(face.lineHeight + rowGap))
        }
    }

    private func creditsHeight(width: CGFloat) -> CGFloat {
        guard !credits.isEmpty else { return 0 }
        return creditPlans(width: width).reduce(0) { $0 + $1.height } + CGFloat(credits.count - 1) * 2 + PLSpace.s4
    }

    /// What a page draws: its tallest column, where on the last page the last column also holds the credits and `tail`.
    func pageHeight(_ page: [[ChartSectionModel]], size: CGFloat, in area: CGSize, tail: CGFloat, credits: Bool) -> CGFloat {
        let width = columnWidth(size, count: max(page.count, 1), in: area)
        let gap = size * ChartSpacing.section
        let footer = credits ? creditsHeight(width: width) + tail : 0
        return page.enumerated().map { index, column in
            column.enumerated().reduce(CGFloat(0)) { $0 + ($1.offset > 0 ? gap : 0) + sectionHeight($1.element, size: size, width: width) }
                + (index == page.count - 1 ? footer : 0)
        }.max() ?? 0
    }

    /// Takes sections from the front of `rest` into one page of `count` columns of `height` (the last of `lastHeight`). With
    /// `overflow` the last column takes everything left.
    private func packPage(
        _ rest: inout [ChartSectionModel], height fullHeight: CGFloat, lastHeight: CGFloat, count: Int, width: CGFloat, size: CGFloat, overflow: Bool
    ) -> [[ChartSectionModel]] {
        let gap = size * ChartSpacing.section
        var columns: [[ChartSectionModel]] = []
        var column: [ChartSectionModel] = []
        var used: CGFloat = 0
        func close() {
            columns.append(column)
            column = []
            used = 0
        }
        while columns.count < count, let s = rest.first {
            let height = columns.count == count - 1 ? lastHeight : fullHeight
            let h = sectionHeight(s, size: size, width: width)
            let needed = (column.isEmpty ? 0 : gap) + h
            if used + needed <= height || overflow && columns.count == count - 1 {
                column.append(s)
                used += needed
                rest.removeFirst()
                continue
            }
            // A section that fits a column alone moves whole, unless that leaves this column under a third full: a short Intro or Chorus
            // then stood alone and the next section took the whole next column. That section is split instead, as when taller than a column.
            // Only into a column that has a next one on the same page: the last column's end is a page turn, and a section that fits a column never splits across one.
            if !column.isEmpty, h <= height, used >= height * Self.mostlyEmpty || columns.count == count - 1 {
                close()
                continue
            }
            // Taller than a column: take as many lines as fit, then continue in the next column.
            let room = height - used - (column.isEmpty ? 0 : gap)
            var head = s
            head.lines = []
            var tailPart = s
            tailPart.label = nil
            tailPart.note = nil
            tailPart.continues = s.label ?? s.continues
            var headHeight: CGFloat = 0
            while let line = tailPart.lines.first {
                var trial = head
                trial.lines.append(line)
                let th = sectionHeight(trial, size: size, width: width)
                if th > room, !head.lines.isEmpty || !column.isEmpty { break }
                head = trial
                headHeight = th
                tailPart.lines.removeFirst()
                tailPart.lineOffset += 1
                if th > room { break }
            }
            if head.lines.isEmpty {
                // Not a line fits here: the whole section moves on, or stands alone in an empty column when nothing would hold it.
                if column.isEmpty {
                    column.append(s)
                    rest.removeFirst()
                }
                close()
                continue
            }
            column.append(head)
            used += (column.count > 1 ? gap : 0) + headHeight
            rest.removeFirst()
            if !tailPart.lines.isEmpty { rest.insert(tailPart, at: 0) }
            close()
        }
        if !column.isEmpty || columns.isEmpty { columns.append(column) }
        while columns.count < count { columns.append([]) }
        return columns
    }

    // MARK: Measuring

    /// The screen's scale the fit measures on.
    private var scale: CGFloat { displayScale > 0 ? displayScale : 3 }

    private func scaled(_ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits)
    }

    /// The size the chart's face is drawn at. SwiftUI draws a Dynamic Type face (`Font.custom(_:size:relativeTo:)`) at the whole point nearest
    /// UIFontMetrics' size: 25 pt where UIFontMetrics gives a 2x screen 25.5. Given a scale of 1, UIFontMetrics rounds to whole points itself.
    private func faceSize(_ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits.modifyingTraits { $0.displayScale = 1 })
    }

    private func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
        MeasureCache.shared.font(name, size, style, traits.preferredContentSizeCategory) {
            UIFont(name: name, size: faceSize(size, style)) ?? UIFont.systemFont(ofSize: faceSize(size, style))
        }
    }

    /// Up to the screen's next whole pixel, where SwiftUI stands each text's width and height.
    private func onPixels(_ length: CGFloat) -> CGFloat {
        (length * scale).rounded(.up) / scale
    }

    private func lineHeight(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        onPixels(font(name, size, style).lineHeight)
    }

    /// With `asName`, as `PLFont.sansText` draws a chord's name: the characters the face lacks, such as ♭ and ♯, in the system font, which
    /// `sansText` sizes with UIFontMetrics itself.
    private func textWidth(_ text: String, _ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, asName: Bool = false) -> CGFloat {
        let width = MeasureCache.shared.width(text, name, size, style, traits.preferredContentSizeCategory, asName: asName) {
            let face = font(name, size, style)
            let attributed =
                asName ? PLFont.sansAttributed(text, face: face, systemSize: scaled(size, style)) : NSAttributedString(string: text, attributes: [.font: face])
            // SwiftUI's Text takes its width from Core Text's line. NSString's differs from it in the last digits, so a width that lands on
            // a pixel stood on the next pixel in one measure and not the other: "well with my " at 25 pt.
            return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
        }
        return onPixels(width)
    }

    /// The height of a section: its heading blocks and lines as planned, a line's gap apart.
    func sectionHeight(_ s: ChartSectionModel, size: CGFloat, width: CGFloat) -> CGFloat {
        let lines = s.repeatOf == nil ? s.lines.map { lineExtent($0, size: size, width: width) } : []
        return ChartPlan.sectionHeight(
            heading: headingPlan(s, size: size, width: width), lines: lines, isRepeat: s.repeatOf != nil, lineGap: size * ChartSpacing.line)
    }

    private func chipHeight(_ size: CGFloat) -> CGFloat {
        lineHeight("Newsreader-MediumItalic", size * 0.72, .caption1) + 2
    }

    /// A section's heading blocks as PLChordChart draws them: the name with its note (the note under a name it does not fit beside), or the
    /// carried-on name, and a repeat's sign.
    func headingPlan(_ s: ChartSectionModel, size: CGFloat, width: CGFloat) -> ChartHeadingPlan {
        var plan = ChartHeadingPlan()
        let spacing = size * ChartSpacing.line
        if s.label != nil || (showNotes && s.note != nil) {
            let tagH = s.label == nil ? 0 : tagHeight(size)
            // A note wider than the column wraps inside its chip, whose two points of padding stand once around its rows.
            let noteRows: CGFloat = {
                guard let note = s.note, showNotes else { return 1 }
                let face = font("Newsreader-MediumItalic", size * 0.72, .caption1)
                let wrapped = (note as NSString).boundingRect(
                    with: CGSize(width: max(width - 16, 1), height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                    attributes: [.font: face], context: nil
                ).height
                return max((wrapped / face.lineHeight).rounded(), 1)
            }()
            let noteH = showNotes && s.note != nil ? (chipHeight(size) - 2) * noteRows + 2 : 0
            // A note with no name stands alone, so it wraps in the column like a stacked one.
            if showNotes, let note = s.note,
                s.label == nil
                    || tagWidth(s.label ?? "", size) + PLSpace.s4 + textWidth(note, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 > width
            {
                plan.header = ChartHeadingBlock(stacked: true, height: tagH + (s.label == nil ? 0 : spacing) + noteH)
            } else {
                plan.header = ChartHeadingBlock(stacked: false, height: max(tagH, noteH))
            }
        } else if let carried = s.continues {
            plan.header = tagWords(
                tag: carried, wordsWidth: textWidth(ChartSectionModel.continuedWord, "Figtree-SemiBold", size * 0.85, .body), icon: false, size: size,
                width: width)
        }
        if let again = s.repeatOf {
            plan.again = tagWords(
                tag: ChartSectionModel.withoutCount(again),
                wordsWidth: textWidth(ChartSectionModel.againWord(count: s.repeatCount), "Figtree-SemiBold", size * 0.85, .body), icon: true, size: size,
                width: width)
        }
        return plan
    }

    /// A section name's tag as PLChordChart.tag draws it: the name in capitals, tracked, with its padding at the sides.
    private func tagWidth(_ label: String, _ size: CGFloat) -> CGFloat {
        let tagSize = size * SectionTag.textScale
        let text = textWidth(label.uppercased(), "Figtree-Bold", tagSize, .caption1) + scaled(tagSize * SectionTag.tracking, .caption1) * CGFloat(label.count)
        return (text + 2 * size * SectionTag.padH).rounded(.up)
    }

    /// A tag with its words after it (PLChordChart.tagRow): one row, or the words under the tag where the column is too narrow for both.
    private func tagWords(tag: String, wordsWidth: CGFloat, icon: Bool, size: CGFloat, width: CGFloat) -> ChartHeadingBlock {
        let gap = size * SectionTag.rowGap
        let words = wordsWidth + (icon ? size * 0.8 + gap : 0)
        let wordsHeight = max(lineHeight("Figtree-SemiBold", size * 0.85, .body), icon ? size * 0.8 : 0)
        if tagWidth(tag, size) + gap + words <= width { return ChartHeadingBlock(stacked: false, height: max(tagHeight(size), wordsHeight)) }
        return ChartHeadingBlock(stacked: true, height: tagHeight(size) + size * ChartSpacing.line + wordsHeight)
    }

    private func tagHeight(_ size: CGFloat) -> CGFloat {
        lineHeight("Figtree-Bold", size * SectionTag.textScale, .caption1) + 2 * size * SectionTag.padV
    }

    private func chordWidth(_ chord: String, size: CGFloat) -> CGFloat {
        textWidth(display.shown(for: chord), "Figtree-Bold", size * 0.92, .body, asName: true) + size * 0.35
    }

    private func lyricWidth(_ text: String, size: CGFloat, hasChords: Bool) -> CGFloat {
        textWidth(text.isEmpty && hasChords ? " " : text, "Figtree-Regular", size, .body)
    }

    /// The lyrics' hyphen, the unit of a split word's room (SplitWord).
    private func hyphenWidth(size: CGFloat) -> CGFloat {
        textWidth("-", "Figtree-Regular", size, .body)
    }

    /// Each piece as the chart's line layout measures it.
    func wrapItems(_ pieces: [ChartLinePiece], size: CGFloat, hasChords: Bool) -> [ChartLineWrap.Item] {
        let joins = SplitWord.joins(pieces)
        return zip(pieces, joins).map { piece, joins in
            ChartLineWrap.Item(
                width: lyricWidth(piece.text, size: size, hasChords: hasChords),
                chordWidth: piece.chord.map { chordWidth($0, size: size) } ?? 0, startsWord: piece.startsWord,
                hyphen: hasChords && joins ? hyphenWidth(size: size) : 0, blank: piece.text.isEmpty)
        }
    }

    /// A bar row draws one box per bar, wrapping between boxes; a lyrics-only chart leaves it out.
    private func barRowHeight(_ row: BarRow, size: CGFloat, width: CGFloat) -> CGFloat {
        if lyricsOnly { return 0 }
        let chordH = max(size * ChartSpacing.chordRow, lineHeight("Figtree-Bold", size * 0.92, .body))
        let boxH = chordH + 2 * size * BarGrid.padV
        func cellWidth(_ cell: String?) -> CGFloat { cell.map { chordWidth($0, size: size) } ?? textWidth("–", "Figtree-Bold", size * 0.92, .body) }
        let widths = row.bars.map { bar -> CGFloat in
            let cells = BarRow.cells(of: bar)
            return cells.reduce(0) { $0 + cellWidth($1) } + CGFloat(cells.count - 1) * size * BarGrid.cellGap + 2 * size * BarGrid.padH
        }
        // The printed count ("x2") is one more child of the same flow, and PLFlowLayout wraps past width + 0.5.
        let extraWidth = row.extra.map { textWidth($0, "Figtree-Bold", size * 0.8, .body) }
        var rows = 1
        var x: CGFloat = 0
        for w in widths + (extraWidth.map { [$0] } ?? []) {
            if x > 0 && x + w > width + 0.5 {
                rows += 1
                x = 0
            }
            x += w + size * BarGrid.gap
        }
        return CGFloat(rows) * boxH + CGFloat(rows - 1) * size * BarGrid.gap + size * ChartSpacing.underChord
    }

    /// The width of a line drawn on one row as whole segments, each with room for its chord (`ChartLinePlan.Kind.wholeSegments`), a syllable split from
    /// the rest of its word with room for the hyphen between, and its note after them.
    private func oneRowWidth(_ line: ChartLineModel, size: CGFloat, hasChords: Bool) -> CGFloat {
        let noteWidth = showNotes ? line.note.map { textWidth($0, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 + size * 0.6 } : nil
        return oneRowRuns(line, size: size, hasChords: hasChords).reduce(noteWidth ?? 0) { $0 + $1.width }
    }

    /// The runs of a one-row line, each a part alone or a syllable with the rest of its word: its segments' widths, and the hyphen's room.
    private func oneRowRuns(
        _ line: ChartLineModel, size: CGFloat, hasChords: Bool
    ) -> [(run: Range<Int>, widths: [CGFloat], syllable: CGFloat, room: CGFloat?, width: CGFloat)] {
        let segments = line.segments
        func words(_ i: Int) -> CGFloat { lyricWidth(segments[i].text, size: size, hasChords: hasChords) }
        func width(_ i: Int) -> CGFloat {
            guard hasChords, let c = segments[i].chord else { return words(i) }
            return max(words(i), chordWidth(c, size: size))
        }
        let next = hasChords ? SplitWord.nextSyllable(segments.map(\.text)) : segments.map { _ in nil }
        return SplitWord.runs(next).map { run in
            let widths = run.map(width)
            let syllable = words(run.lowerBound)
            var total = widths.reduce(0, +)
            var room: CGFloat?
            if next[run.lowerBound] != nil, let hyphen = SplitWord.hyphenRoom(gap: total - syllable, hyphen: hyphenWidth(size: size)) {
                room = hyphen
                total = max(total, syllable + hyphen)
            }
            return (run, widths, syllable, room, total)
        }
    }

    /// Packing asks the height of the same line at the same size and width many times over (each size tried, each column count, both packings
    /// of a page, each line added to a split section); planning it each time made fitting every bundled song in three iPhone areas take 40 s
    /// in a test build. The key holds everything a plan depends on.
    private func lineExtent(_ line: ChartLineModel, size: CGFloat, width: CGFloat) -> ChartLinePlan {
        let key = MeasureCache.LineKey(
            line: line, size: size, width: width, lyricsOnly: lyricsOnly, showNotes: showNotes, display: display, beatsPerBar: beatsPerBar,
            category: traits.preferredContentSizeCategory, scale: scale)
        // Only what a height needs is kept: a plan's frames would hold several times the memory of every size and width packing tries.
        return MeasureCache.shared.linePlan(key) {
            let plan = linePlan(line, size: size, width: width, findsWords: false)
            return ChartLinePlan(kind: plan.kind, height: plan.height, gap: plan.gap)
        }
    }

    /// A line as it is drawn at `size` in a column `width` wide: for the chosen layout's lines, not for packing (`lineExtent`), which has no
    /// use for where the words of a whole segment stand (`findsWords`).
    func linePlan(_ line: ChartLineModel, size: CGFloat, width: CGFloat, findsWords: Bool = true) -> ChartLinePlan {
        let chip = chipHeight(size)
        if let row = BarRow(line, beatsPerBar: beatsPerBar) { return ChartLinePlan(kind: .barRow, height: barRowHeight(row, size: size, width: width)) }
        let hasChords = !lyricsOnly && line.hasChords
        let lyricH = lineHeight("Figtree-Regular", size, .body)
        let chordH = hasChords ? max(size * ChartSpacing.chordRow, lineHeight("Figtree-Bold", size * 0.92, .body)) : 0
        let gap = size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric)
        let notePad = size * 0.6
        let noteWidth = showNotes ? line.note.map { textWidth($0, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 + notePad } : nil
        if drawsOnOneRow(line, size: size, width: width) {
            // Every segment is as tall as its chord over its words, the line as tall as that or its note, and each stands on the line's bottom edge.
            let itemHeight = chordH + lyricH
            let rowHeight = max(itemHeight, noteWidth == nil ? 0 : chip)
            var plan = ChartLinePlan(kind: .wholeSegments, height: rowHeight + gap, gap: gap)
            let words = findsWords ? Dictionary(grouping: line.pieces(showingChords: hasChords), by: \.segment) : [:]
            var x: CGFloat = 0
            for run in oneRowRuns(line, size: size, hasChords: hasChords) {
                var at = x
                for (offset, width) in zip(run.run, run.widths) {
                    var item = ChartLinePlan.Item(
                        index: offset, frame: CGRect(x: at, y: rowHeight - itemHeight, width: width, height: itemHeight), chordHeight: chordH)
                    if offset == run.run.lowerBound, let room = run.room {
                        item.hyphen = CGRect(x: x + run.syllable, y: rowHeight - lyricH, width: room, height: lyricH)
                    }
                    if findsWords {
                        var before = ""
                        item.wordStarts = (words[offset] ?? []).map { word in
                            defer { before += word.text }
                            return before.isEmpty ? 0 : lyricWidth(before, size: size, hasChords: hasChords)
                        }
                        if hasChords, let chord = line.segments[offset].chord { item.chordWidth = chordWidth(chord, size: size) }
                    }
                    plan.items.append(item)
                    at += width
                }
                x += run.width
            }
            if let noteWidth { plan.note = CGRect(x: x + notePad, y: rowHeight - chip, width: noteWidth - notePad, height: chip) }
            return plan
        }
        // Otherwise the rows ChartLineWrap gives it, and only a row with a chord has a chord row.
        let pieces = line.pieces(showingChords: hasChords)
        var items = wrapItems(pieces, size: size, hasChords: hasChords)
        // A word or chord wider than the row wraps inside it (PREB-55), as many lines tall as SwiftUI breaks it into; a note wraps between its words.
        // A word's trailing space hangs past the row's edge without a new line, so the lines are read from the text itself, not from its width.
        func rows(_ text: String, _ face: UIFont, wider: Bool, room: CGFloat) -> CGFloat {
            guard wider else { return 1 }
            let wrapped = (text as NSString).boundingRect(
                with: CGSize(width: max(room, 1), height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, attributes: [.font: face],
                context: nil
            ).height
            return max((wrapped / face.lineHeight).rounded(), 1)
        }
        let lyricFace = font("Figtree-Regular", size, .body)
        let chordFace = font("Figtree-Bold", size * 0.92, .body)
        let lyricLines = zip(pieces, items).map { piece, item in
            rows(piece.text.isEmpty ? " " : piece.text, lyricFace, wider: item.width > width, room: width)
        }
        let chordLines = zip(pieces, items).map { piece, item in
            piece.chord.map { rows(display.shown(for: $0), chordFace, wider: item.chordWidth > width, room: width - size * 0.35) } ?? 1
        }
        var chordParts = (0..<pieces.count).map { pieces[$0].chord == nil ? 0 : chordH * chordLines[$0] }
        var lyricParts = (0..<pieces.count).map { lyricH * lyricLines[$0] }
        var noteLines: CGFloat = 1
        if let noteWidth, let note = line.note {
            items.append(ChartLineWrap.Item(width: noteWidth))
            let noteFont = font("Newsreader-MediumItalic", size * 0.72, .caption1)
            let wrapped = (note as NSString).boundingRect(
                with: CGSize(width: width - 16 - notePad, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                attributes: [.font: noteFont], context: nil
            ).height
            noteLines = noteWidth > width ? max((wrapped / noteFont.lineHeight).rounded(), 1) : 1
            chordParts.append(0)
            // The chip's two points of padding stand once around a wrapped note, not once per row of it.
            lyricParts.append((chip - 2) * noteLines + 2)
        }
        let heights = zip(chordParts, lyricParts).map { $0 + $1 }
        let placed = ChartLineWrap.place(items, in: width)
        // A row is as tall as its tallest chord over its tallest words, as the line's own layout stacks them, not its tallest piece.
        var rowChord: [Int: CGFloat] = [:]
        var rowLyric: [Int: CGFloat] = [:]
        for (i, placement) in placed.enumerated() {
            rowChord[placement.row] = max(rowChord[placement.row] ?? 0, chordParts[i])
            rowLyric[placement.row] = max(rowLyric[placement.row] ?? 0, lyricParts[i])
        }
        let rowHeights = rowChord.merging(rowLyric) { $0 + $1 }
        var tops: [Int: CGFloat] = [:]
        var y: CGFloat = 0
        for row in rowHeights.keys.sorted() {
            tops[row] = y
            y += rowHeights[row]!
        }
        var plan = ChartLinePlan(kind: .wordByWord, height: y + gap, gap: gap)
        for (i, placement) in placed.enumerated() {
            let bottom = tops[placement.row]! + rowHeights[placement.row]!
            if i == pieces.count {
                let chipWidth = min(items[i].width, width) - notePad
                plan.note = CGRect(x: placement.x + notePad, y: bottom - heights[i], width: chipWidth, height: heights[i])
                continue
            }
            let wraps = items[i].width > width
            let frameWidth = wraps || (pieces[i].chord != nil && items[i].chordWidth > width) ? width : items[i].width
            // Every piece of a row takes the row's whole height, its content standing on the bottom: the accessibility tree orders a row's
            // elements by their tops, so a shorter piece with no chord would be read after the pieces with chords that follow it. The chart
            // keeps a piece's ink frame on its chord or its words, not on this frame.
            var item = ChartLinePlan.Item(
                index: i,
                frame: CGRect(x: placement.x, y: tops[placement.row]!, width: frameWidth, height: rowHeights[placement.row]!),
                chordHeight: pieces[i].chord == nil ? 0 : chordH * chordLines[i], wraps: wraps,
                chordWraps: pieces[i].chord != nil && items[i].chordWidth > width)
            item.chordWidth = items[i].chordWidth
            if let from = placement.hyphenFrom { item.hyphen = CGRect(x: from, y: bottom - lyricH, width: placement.x - from, height: lyricH) }
            plan.items.append(item)
        }
        return plan
    }
}

/// Fonts, text widths and line plans the fit has already measured. A fit measures the same words and lines at the same sizes again and
/// again (every size it tries, every refit while a song opens), so the answers are kept. Each key holds everything a measurement depends on.
private final class MeasureCache: @unchecked Sendable {
    static let shared = MeasureCache()
    private struct FontKey: Hashable { var name: String, size: CGFloat, style: UIFont.TextStyle, category: UIContentSizeCategory }
    private struct WidthKey: Hashable { var text: String, font: FontKey, asName: Bool }
    struct LineKey: Hashable {
        var line: ChartLineModel, size: CGFloat, width: CGFloat, lyricsOnly: Bool, showNotes: Bool, display: ChordDisplay, beatsPerBar: Int
        var category: UIContentSizeCategory, scale: CGFloat
    }
    /// A library of long charts measured in one session stays far below this; it only stops growth without end.
    private static let limit = 200_000
    private let fonts = ShardedCache<FontKey, UIFont>(limit: limit)
    private let widths = ShardedCache<WidthKey, CGFloat>(limit: limit)
    private let linePlans = ShardedCache<LineKey, ChartLinePlan>(limit: limit)

    func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ category: UIContentSizeCategory, make: () -> UIFont) -> UIFont {
        fonts.value(for: FontKey(name: name, size: size, style: style, category: category), make: make)
    }

    func width(
        _ text: String, _ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ category: UIContentSizeCategory, asName: Bool,
        make: () -> CGFloat
    ) -> CGFloat {
        let font = FontKey(name: name, size: size, style: style, category: category)
        return widths.value(for: WidthKey(text: text, font: font, asName: asName), make: make)
    }

    func linePlan(_ key: LineKey, make: () -> ChartLinePlan) -> ChartLinePlan {
        linePlans.value(for: key, make: make)
    }
}

/// A dictionary behind several locks, so a fit running on many cores rarely waits on another. A key is hashed once, before any lock is taken,
/// because hashing a whole chart line (its text and chords) is the costly part; the hash picks the shard and is what the shard hashes again.
private final class ShardedCache<Key: Hashable, Value>: @unchecked Sendable {
    private struct Hashed: Hashable {
        let key: Key
        let hash: Int
        init(_ key: Key) {
            self.key = key
            hash = key.hashValue
        }
        func hash(into hasher: inout Hasher) { hasher.combine(hash) }
        static func == (a: Hashed, b: Hashed) -> Bool { a.hash == b.hash && a.key == b.key }
    }
    private final class Shard: @unchecked Sendable {
        let lock = NSLock()
        var values: [Hashed: Value] = [:]
    }
    private let shards: [Shard]
    private let limitPerShard: Int

    init(limit: Int) {
        shards = (0..<16).map { _ in Shard() }
        limitPerShard = max(limit / shards.count, 1)
    }

    func value(for key: Key, make: () -> Value) -> Value {
        let hashed = Hashed(key)
        let shard = shards[Int(UInt(bitPattern: hashed.hash) % UInt(shards.count))]
        if let value = shard.lock.withLock({ shard.values[hashed] }) { return value }
        // Measuring outside the lock keeps a slow measurement from holding up the other keys of its shard.
        let value = make()
        shard.lock.withLock {
            if shard.values.count >= limitPerShard { shard.values.removeAll(keepingCapacity: true) }
            shard.values[hashed] = value
        }
        return value
    }
}
