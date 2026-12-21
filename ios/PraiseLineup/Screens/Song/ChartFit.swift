import ChordKit
import CoreText
import SwiftUI
import UIKit

/// How a chart is shown: one text size, sections laid into columns, and pages when even the smallest size overflows.
struct ChartLayout: Equatable {
    var size: CGFloat
    /// pages[page][column] = the sections (split where a section was taller than a column).
    var pages: [[[ChartSectionModel]]]
    /// How the chart draws each line of words at this size in these columns, where the fit can tell (`ChartFitter.drawsOnOneRow`): true on
    /// one row as whole segments, false wrapped between words. The chart builds only that drawing; a line left out it measures itself.
    var lineRows: [ChartLineModel: Bool] = [:]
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
    /// The screen's scale. Below 3x the fit measures text as SwiftUI lays it out on that screen (`measuresAsDrawn`). It stays out of `traits`,
    /// from which the fit's fonts are scaled: UIFontMetrics given a scale rounds a size to its pixels (25.5 pt at 2x, 25.33 at 3x).
    var displayScale: CGFloat = 0

    static let largestSize: CGFloat = 30
    /// The largest size Fit to screen enlarges a short song to on an iPhone: the app's normal chart size. Long songs still shrink below it.
    static let iphoneFitLimit: CGFloat = 18
    /// Analytic measuring is a point or two off SwiftUI's; this keeps the fitted chart inside the screen.
    static let slack: CGFloat = 0.97
    /// A column under this share of its height is mostly empty: the section after it is split into it rather than moved whole.
    static let mostlyEmpty: CGFloat = 1.0 / 3
    /// Auto takes one column where two would make each narrower than this many text sizes (PLS-585).
    static let minColumnSizes: CGFloat = 7
    /// At 3x this measure of a line runs up to this factor either side of SwiftUI's text, as measured at the accessibility sizes: it scales each
    /// face to UIFontMetrics' size, where SwiftUI draws the nearest whole point. A line that ends within this factor of its row's end may be
    /// drawn either way (`drawsOnOneRow`, `measuredLineHeight`).
    static let measureSpread: CGFloat = 1.03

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
        chosen.lineRows = lineRows(size: chosen.size, width: columnWidth(chosen.size, count: chosen.columns, in: area))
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
            return pageHeight(layout.pages[i], size: layout.size, in: area, tail: last ? tail : 0, credits: last) <= area.height * Self.slack + 0.01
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

    /// How the chart draws `line` in a column `width` wide: true on one row as whole segments, false wrapped between words, as ViewThatFits
    /// would choose from SwiftUI's own measure; nil where this measure cannot tell (testTheFitTellsHowTheChartDrawsEachLine). At 3x it runs a
    /// little either side of SwiftUI's text at the accessibility sizes, so a line that ends within 3% of the row's end is nil; below 3x it
    /// measures SwiftUI's own widths, so only a line that ends within a pixel of the row's end is.
    func drawsOnOneRow(_ line: ChartLineModel, size: CGFloat, width: CGFloat) -> Bool? {
        let hasChords = !lyricsOnly && line.hasChords
        if measuresAsDrawn {
            let drawn = oneRowWidth(line, size: size, hasChords: hasChords)
            if drawn < width - 1 / displayScale { return true }
            if drawn > width + 1 / displayScale { return false }
            return nil
        }
        if oneRowWidth(line, size: size, hasChords: hasChords) * Self.measureSpread <= width { return true }
        if oneRowWidth(line, size: size, hasChords: hasChords, rounded: false) / Self.measureSpread > width { return false }
        return nil
    }

    /// `drawsOnOneRow` for every line the chart draws as words: not a bar row, nor a line of a section drawn as a repeat.
    private func lineRows(size: CGFloat, width: CGFloat) -> [ChartLineModel: Bool] {
        var rows: [ChartLineModel: Bool] = [:]
        for section in sections where section.repeatOf == nil {
            for line in section.lines where BarRow(line, beatsPerBar: beatsPerBar) == nil {
                rows[line] = drawsOnOneRow(line, size: size, width: width)
            }
        }
        return rows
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
        let columnHeight = area.height * Self.slack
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

    /// The credit lines at the width of the column they stand under, a long one wrapping. `plText` sets a wrapped credit's rows apart by the
    /// style's line height less the face's own, scaled with the body text: 4 pt a row at Accessibility XXL, where each credit wraps.
    private func creditsHeight(width: CGFloat) -> CGFloat {
        guard !credits.isEmpty else { return 0 }
        let style = PLText.caption.token
        let face = font(PLFont.faceName(family: style.family, weight: style.weight), style.size, .caption1)
        let rowGap = max(0, (style.lineHeight - style.size * 1.2) * scaled(1, .body))
        let lines = credits.reduce(CGFloat(0)) { total, credit in
            let wrapped = (credit as NSString).boundingRect(
                with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, attributes: [.font: face], context: nil
            ).height
            let rows = max(1, (wrapped / face.lineHeight).rounded())
            return total + max(wrapped.rounded(.up), face.lineHeight.rounded(.up)) + (rows - 1) * rowGap
        }
        return lines + CGFloat(credits.count - 1) * 2 + PLSpace.s4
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

    private func scaled(_ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits)
    }

    /// The size the chart's face is drawn at. SwiftUI draws a Dynamic Type face (`Font.custom(_:size:relativeTo:)`) at the whole point nearest
    /// UIFontMetrics' size: 25 pt where UIFontMetrics gives a 2x screen 25.5. Given a scale of 1, UIFontMetrics rounds to whole points itself.
    private func faceSize(_ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        guard measuresAsDrawn else { return scaled(size, style) }
        return UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: traits.modifyingTraits { $0.displayScale = 1 })
    }

    private func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
        MeasureCache.shared.font(name, size, style, traits.preferredContentSizeCategory, asDrawn: measuresAsDrawn) {
            UIFont(name: name, size: faceSize(size, style)) ?? UIFont.systemFont(ofSize: faceSize(size, style))
        }
    }

    /// Up to the screen's next whole pixel, where SwiftUI stands each text's width and height.
    private func onPixels(_ length: CGFloat) -> CGFloat {
        (length * displayScale).rounded(.up) / displayScale
    }

    private func lineHeight(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> CGFloat {
        let height = font(name, size, style).lineHeight
        return measuresAsDrawn ? onPixels(height) : height.rounded(.up)
    }

    /// With `asName`, as `PLFont.sansText` draws a chord's name: the characters the face lacks, such as ♭ and ♯, in the system font, which
    /// `sansText` sizes with UIFontMetrics itself.
    private func textWidth(_ text: String, _ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, asName: Bool = false) -> CGFloat {
        let width = MeasureCache.shared.width(text, name, size, style, traits.preferredContentSizeCategory, asDrawn: measuresAsDrawn, asName: asName) {
            let face = font(name, size, style)
            let attributed =
                asName ? PLFont.sansAttributed(text, face: face, systemSize: scaled(size, style)) : NSAttributedString(string: text, attributes: [.font: face])
            guard measuresAsDrawn else { return asName ? attributed.size().width : (text as NSString).size(withAttributes: [.font: face]).width }
            // SwiftUI's Text takes its width from Core Text's line. NSString's differs from it in the last digits, so a width that lands on
            // a pixel stood on the next pixel in one measure and not the other: "well with my " at 25 pt.
            return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
        }
        return measuresAsDrawn ? onPixels(width) : width
    }

    func sectionHeight(_ s: ChartSectionModel, size: CGFloat, width: CGFloat) -> CGFloat {
        var h: CGFloat = 0
        let spacing = size * ChartSpacing.line
        let chipHeight = lineHeight("Newsreader-MediumItalic", size * 0.72, .caption1) + 2
        if s.label != nil || (showNotes && s.note != nil) {
            let tagH = s.label == nil ? 0 : tagHeight(size)
            let noteH = showNotes && s.note != nil ? chipHeight : 0
            if let label = s.label, showNotes, let note = s.note,
                tagWidth(label, size) + PLSpace.s4 + textWidth(note, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 > width
            {
                h += tagH + spacing + noteH  // the note stands under a tag it does not fit beside
            } else {
                h += max(tagH, noteH)
            }
        } else if let carried = s.continues {
            h += tagWordsHeight(
                tag: carried, wordsWidth: textWidth(ChartSectionModel.continuedWord, "Figtree-SemiBold", size * 0.85, .body), icon: false, size: size,
                width: width)
        }
        if let again = s.repeatOf {
            h +=
                (h > 0 ? spacing : 0)
                + tagWordsHeight(
                    tag: ChartSectionModel.withoutCount(again),
                    wordsWidth: textWidth(ChartSectionModel.againWord(count: s.repeatCount), "Figtree-SemiBold", size * 0.85, .body), icon: true, size: size,
                    width: width)
            return h
        }
        for line in s.lines {
            h += (h > 0 ? spacing : 0) + self.lineHeight(line, size: size, width: width, chipHeight: chipHeight)
        }
        return h
    }

    /// A section name's tag as PLChordChart.tag draws it: the name in capitals, tracked, with its padding at the sides.
    private func tagWidth(_ label: String, _ size: CGFloat) -> CGFloat {
        let tagSize = size * SectionTag.textScale
        let text = textWidth(label.uppercased(), "Figtree-Bold", tagSize, .caption1) + scaled(tagSize * SectionTag.tracking, .caption1) * CGFloat(label.count)
        return (text + 2 * size * SectionTag.padH).rounded(.up)
    }

    /// A tag with its words after it (PLChordChart.tagRow): one row, or the words under the tag where the column is too narrow for both.
    private func tagWordsHeight(tag: String, wordsWidth: CGFloat, icon: Bool, size: CGFloat, width: CGFloat) -> CGFloat {
        let gap = size * SectionTag.rowGap
        let words = wordsWidth + (icon ? size * 0.8 + gap : 0)
        let wordsHeight = max(lineHeight("Figtree-SemiBold", size * 0.85, .body), icon ? size * 0.8 : 0)
        if tagWidth(tag, size) + gap + words <= width { return max(tagHeight(size), wordsHeight) }
        return tagHeight(size) + size * ChartSpacing.line + wordsHeight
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

    /// Each piece as the chart's line layout measures it. At 3x each width is rounded up to a whole point; below 3x the widths are SwiftUI's own.
    func wrapItems(_ pieces: [ChartLinePiece], size: CGFloat, hasChords: Bool) -> [ChartLineWrap.Item] {
        let joins = SplitWord.joins(pieces)
        let round: (CGFloat) -> CGFloat = measuresAsDrawn ? { $0 } : { $0.rounded(.up) }
        return zip(pieces, joins).map { piece, joins in
            ChartLineWrap.Item(
                width: round(lyricWidth(piece.text, size: size, hasChords: hasChords)),
                chordWidth: piece.chord.map { round(chordWidth($0, size: size)) } ?? 0, startsWord: piece.startsWord,
                hyphen: hasChords && joins ? hyphenWidth(size: size) : 0, blank: piece.text.isEmpty,
                hyphenSlack: hasChords && joins && !measuresAsDrawn ? 1 : 0)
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

    /// The width of a line drawn on one row as whole segments, each with room for its chord (PLChartSegmentLayout), a syllable split from
    /// the rest of its word with room for the hyphen between (PLSplitWordLayout), and its note after them; with `rounded` at 3x, each segment
    /// and each hyphen's reach rounded up to a whole point. Below 3x the widths are SwiftUI's own and stay as they are.
    private func oneRowWidth(_ line: ChartLineModel, size: CGFloat, hasChords: Bool, rounded: Bool = true) -> CGFloat {
        let noteWidth = showNotes ? line.note.map { textWidth($0, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 + size * 0.6 } : nil
        let segments = line.segments
        func round(_ w: CGFloat) -> CGFloat { rounded && !measuresAsDrawn ? w.rounded(.up) : w }
        func words(_ i: Int) -> CGFloat { lyricWidth(segments[i].text, size: size, hasChords: hasChords) }
        func width(_ i: Int) -> CGFloat {
            guard hasChords, let c = segments[i].chord else { return words(i) }
            return max(words(i), chordWidth(c, size: size))
        }
        let next = hasChords ? SplitWord.nextSyllable(segments.map(\.text)) : segments.map { _ in nil }
        return SplitWord.runs(next).reduce(noteWidth ?? 0) { total, run in
            let widths = run.map(width)
            var w = widths.map(round).reduce(0, +)
            let syllable = words(run.lowerBound)
            if next[run.lowerBound] != nil, let room = SplitWord.hyphenRoom(gap: widths.reduce(0, +) - syllable, hyphen: hyphenWidth(size: size)) {
                w = max(w, round(syllable + room))
            }
            return total + w
        }
    }

    /// Packing asks the height of the same line at the same size and width many times over (each size tried, each column count, both packings
    /// of a page, each line added to a split section); measuring it each time made fitting every bundled song in three iPhone areas take 40 s
    /// in a test build. `chipHeight` follows from the size and the text size, both in the key.
    private func lineHeight(_ line: ChartLineModel, size: CGFloat, width: CGFloat, chipHeight: CGFloat) -> CGFloat {
        let key = MeasureCache.LineKey(
            line: line, size: size, width: width, lyricsOnly: lyricsOnly, showNotes: showNotes, display: display, beatsPerBar: beatsPerBar,
            category: traits.preferredContentSizeCategory, scale: displayScale)
        return MeasureCache.shared.lineHeight(key) { measuredLineHeight(line, size: size, width: width, chipHeight: chipHeight) }
    }

    private func measuredLineHeight(_ line: ChartLineModel, size: CGFloat, width: CGFloat, chipHeight: CGFloat) -> CGFloat {
        if let row = BarRow(line, beatsPerBar: beatsPerBar) { return barRowHeight(row, size: size, width: width) }
        let hasChords = !lyricsOnly && line.hasChords
        let lyricH = lineHeight("Figtree-Regular", size, .body)
        let chordH = hasChords ? max(size * ChartSpacing.chordRow, lineHeight("Figtree-Bold", size * 0.92, .body)) : 0
        let bottom = size * (hasChords ? ChartSpacing.underChord : ChartSpacing.underLyric)
        let noteWidth = showNotes ? line.note.map { textWidth($0, "Newsreader-MediumItalic", size * 0.72, .caption1) + 16 + size * 0.6 } : nil
        // The chart draws a line that fits one row as whole segments, every one with room for a chord.
        let oneRow = max(chordH + lyricH, noteWidth == nil ? 0 : chipHeight) + bottom
        // Otherwise it draws the rows ChartLineWrap gives it, and only a row with a chord has a chord row.
        func wrapped(in width: CGFloat) -> CGFloat {
            let pieces = line.pieces(showingChords: hasChords)
            var items = wrapItems(pieces, size: size, hasChords: hasChords)
            // A word or chord wider than the row wraps inside it, so it stands as many lines tall as it needs; a note wraps between its words.
            func lines(_ itemWidth: CGFloat) -> CGFloat { max((itemWidth / width).rounded(.up), 1) }
            var heights = zip(pieces, items).map { piece, item in (piece.chord == nil ? 0 : chordH * lines(item.chordWidth)) + lyricH * lines(item.width) }
            if let noteWidth, let note = line.note {
                items.append(ChartLineWrap.Item(width: noteWidth))
                let noteFont = font("Newsreader-MediumItalic", size * 0.72, .caption1)
                let wrapped = (note as NSString).boundingRect(
                    with: CGSize(width: width - 16 - size * 0.6, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                    attributes: [.font: noteFont], context: nil
                ).height
                heights.append(noteWidth > width ? chipHeight * (wrapped / noteFont.lineHeight).rounded() : chipHeight)
            }
            var rows: [Int: CGFloat] = [:]
            for (i, placement) in ChartLineWrap.place(items, in: width).enumerated() { rows[placement.row] = max(rows[placement.row] ?? 0, heights[i]) }
            return rows.values.reduce(0, +) + bottom
        }
        switch drawsOnOneRow(line, size: size, width: width) {
        case true?: return oneRow
        case false?: return wrapped(in: width)
        case nil:
            // The chart measures this line itself (`lineRows`) with SwiftUI's text, which may draw it either way. Below 3x the line ends within
            // a pixel of the row's end and the fit counts the taller, its rows placed a pixel narrower: counted as one row, a line SwiftUI wrapped
            // ran page 1 of Amazing Grace 27 pt under the page dots on an iPad Pro 11 at Accessibility XXL. At 3x it counts what its measure gives.
            guard measuresAsDrawn else { return oneRowWidth(line, size: size, hasChords: hasChords) <= width ? oneRow : wrapped(in: width) }
            return max(oneRow, wrapped(in: width - 1 / displayScale))
        }
    }

    /// Below 3x the fit measures each text as SwiftUI lays it out on the screen: the face at the whole point size SwiftUI draws (`faceSize`), and
    /// each text's width and height on the screen's pixels (`onPixels`), with no rounding of its own (ChartFitTests' drawing checks at 2x). A 3x
    /// screen, and no scale, as a test gives naming only the text size, keep the measure the drawing checks hold at 3x, so an iPhone's fit stays
    /// as it was.
    private var measuresAsDrawn: Bool { displayScale > 0 && displayScale < 3 }
}

/// Fonts, text widths and line heights the fit has already measured. A fit measures the same words and lines at the same sizes again and
/// again (every size it tries, every refit while a song opens), so the answers are kept. Each key holds everything a measurement depends on.
private final class MeasureCache: @unchecked Sendable {
    static let shared = MeasureCache()
    /// `asDrawn`: the face at the whole point size SwiftUI draws (ChartFitter.faceSize).
    private struct FontKey: Hashable { var name: String, size: CGFloat, style: UIFont.TextStyle, category: UIContentSizeCategory, asDrawn: Bool }
    private struct WidthKey: Hashable { var text: String, font: FontKey, asName: Bool }
    struct LineKey: Hashable {
        var line: ChartLineModel, size: CGFloat, width: CGFloat, lyricsOnly: Bool, showNotes: Bool, display: ChordDisplay, beatsPerBar: Int
        var category: UIContentSizeCategory, scale: CGFloat
    }
    /// A library of long charts measured in one session stays far below this; it only stops growth without end.
    private static let limit = 200_000
    private let fonts = ShardedCache<FontKey, UIFont>(limit: limit)
    private let widths = ShardedCache<WidthKey, CGFloat>(limit: limit)
    private let lineHeights = ShardedCache<LineKey, CGFloat>(limit: limit)

    func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ category: UIContentSizeCategory, asDrawn: Bool, make: () -> UIFont) -> UIFont {
        fonts.value(for: FontKey(name: name, size: size, style: style, category: category, asDrawn: asDrawn), make: make)
    }

    func width(
        _ text: String, _ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ category: UIContentSizeCategory, asDrawn: Bool, asName: Bool,
        make: () -> CGFloat
    ) -> CGFloat {
        let font = FontKey(name: name, size: size, style: style, category: category, asDrawn: asDrawn)
        return widths.value(for: WidthKey(text: text, font: font, asName: asName), make: make)
    }

    func lineHeight(_ key: LineKey, make: () -> CGFloat) -> CGFloat {
        lineHeights.value(for: key, make: make)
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
