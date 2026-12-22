// chart fit and wrapping (every hymn breaks only between words, the fit's row count against the chart drawn on a 3x and a 2x
// screen, a set size stopping where every word fits its column, a word wider than its column wrapping inside it)

import SwiftUI
import UIKit
import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Intent (PRE-9 piece 2, done when): "each hymn fits one iPad screen held sideways at 14 pt and hiding notes reruns the fit".
/// The chart area is an 11-inch iPad in landscape (1194 × 834 pt) less the nav bar, song header, Mark ready row and dock.
final class ChartFitTests: XCTestCase {
    /// Screen less the status and navigation bars, the song header and the dock; the Mark ready row is the fitter's tail.
    static let ipadLandscapeChartArea = CGSize(width: 1194 - 64, height: 834 - 24 - 50 - 90 - 74)
    static let iphoneChartArea = CGSize(width: 402 - 40, height: 874 - 100 - 90 - 74)
    static let readyRow: CGFloat = 76

    private func fitter(_ song: Song, showNotes: Bool = true, lyricsOnly: Bool = false) -> ChartFitter {
        ChartFitter(
            sections: song.chart.sections, display: .identity, lyricsOnly: lyricsOnly, showNotes: showNotes, credits: song.credits,
            traits: UITraitCollection(preferredContentSizeCategory: .large))
    }

    func testEveryHymnFitsOneIPadLandscapeScreenAtFourteenPoints() {
        for song in SampleChurch.songs {
            let layout = fitter(song).layout(in: Self.ipadLandscapeChartArea, smallest: 14, columns: 0, fit: true, tail: Self.readyRow)
            XCTAssertTrue(layout.fitsOnePage, "\(song.title) needs \(layout.pages.count) pages at \(layout.size) pt")
            XCTAssertGreaterThanOrEqual(layout.size, 14, "\(song.title) never goes below the smallest size")
            XCTAssertEqual(
                layout.pages[0].flatMap { $0 }.reduce(0) { $0 + $1.lines.count }, song.chart.sections.reduce(0) { $0 + $1.lines.count },
                "\(song.title): every line is placed")
        }
    }

    /// Intent (PRE-9 piece 2 done-when, "two columns fitted on iPad"): the credits and the Mark ready row are drawn under the
    /// whole chart, so the taller column has to leave them room too; a chart that filled its first column pushed them under the dock.
    func testTwoColumnsLeaveRoomUnderTheTallerColumnForCreditsAndMarkReady() {
        let areas = [Self.ipadLandscapeChartArea, CGSize(width: 1194 - 64, height: 500), CGSize(width: 820 - 64, height: 834 - 24 - 50 - 90 - 74)]
        for song in SampleChurch.songs {
            for area in areas {
                for columns in [0, 2] {
                    let fitter = fitter(song)
                    let layout = fitter.layout(in: area, smallest: 14, columns: columns, fit: true, tail: Self.readyRow)
                    for (i, page) in layout.pages.enumerated() {
                        let last = i == layout.pages.count - 1
                        let drawn = fitter.pageHeight(page, size: layout.size, in: area, tail: last ? Self.readyRow : 0, credits: last)
                        XCTAssertLessThanOrEqual(
                            drawn, area.height,
                            "\(song.title) in \(Int(area.width))×\(Int(area.height)), columns \(columns), page \(i + 1) of \(layout.pages.count) at \(layout.size) pt"
                        )
                    }
                }
            }
        }
    }

    /// PLS-74 (the captain: "prevent me from scrolling to the next page"): the credits and Mark ready stand under the shorter column, so a
    /// chart whose taller column fills the page still fits it when the other column is short. They used to take room under both columns.
    func testCreditsAndMarkReadyTakeTheShorterColumnsRoomNotTheTallerOnes() {
        let song = SampleChurch.songs.first { $0.id == "well" }!
        let lines = song.chart.sections.flatMap(\.lines)
        let tall = ChartSectionModel(label: "Verse", lines: Array(lines.prefix(8)))
        let short = ChartSectionModel(label: "Chorus", lines: Array(lines.suffix(2)))
        let fitter = ChartFitter(
            sections: [tall, short], display: .identity, credits: song.credits, traits: UITraitCollection(preferredContentSizeCategory: .large))
        let width: CGFloat = 1130
        let columnWidth = (width - 14 * 2.2) / 2
        let tallHeight = fitter.sectionHeight(tall, size: 14, width: columnWidth)
        let shortHeight = fitter.sectionHeight(short, size: 14, width: columnWidth)
        XCTAssertGreaterThan(tallHeight, shortHeight + Self.readyRow + 40, "the fixture needs a short column with room for the footer")
        let area = CGSize(width: width, height: tallHeight / ChartFitter.slack + 1)
        let pages = fitter.pages(size: 14, count: 2, in: area, tail: Self.readyRow)
        XCTAssertEqual(pages.count, 1, "the footer fits under the short column")
        XCTAssertEqual(pages[0].map { $0.count }, [1, 1])
        XCTAssertLessThanOrEqual(fitter.pageHeight(pages[0], size: 14, in: area, tail: Self.readyRow, credits: true), area.height)
    }

    /// PLS-74 (three columns on a wide iPad "when every chord line still fits on one row"): a third column is used only at a size where
    /// no chord line wraps, because a wrapped line leaves a chord alone on its own row.
    func testThreeColumnsAreUsedOnlyWhereEveryChordLineStaysOnOneRow() {
        var usedThree = false
        for height in stride(from: 300, through: 700, by: 20) {
            let area = CGSize(width: 1500, height: CGFloat(height))
            for song in SampleChurch.songs {
                let f = fitter(song)
                let layout = f.layout(in: area, smallest: 14, columns: 0, fit: true, tail: Self.readyRow, maxColumns: 3, linesStayWhole: true)
                guard layout.columns == 3 else { continue }
                usedThree = true
                let width = (area.width - 2 * layout.size * 2.2) / 3
                XCTAssertTrue(
                    f.keepsLinesOnOneRow(size: layout.size, width: width), "\(song.title) at \(layout.size) pt in \(height) pt wraps a line in three columns")
            }
        }
        XCTAssertTrue(usedThree, "no sample song used three columns, so this run proved nothing")
        let narrow = fitter(SampleChurch.songs[0]).layout(
            in: CGSize(width: 1130, height: 400), smallest: 14, columns: 0, fit: true, maxColumns: 3, linesStayWhole: true)
        XCTAssertLessThanOrEqual(narrow.columns, 3)
    }

    func testHidingNotesRerunsTheFitAndCanGrowTheText() {
        let song = SampleChurch.songs.first { $0.id == "grace" }!
        let verse1 = song.chart.sections[0]
        XCTAssertLessThan(
            fitter(song, showNotes: false).sectionHeight(verse1, size: 14, width: 200),
            fitter(song, showNotes: true).sectionHeight(verse1, size: 14, width: 200), "the note chip takes room on its line")
        var grew = false
        for height in stride(from: 200, through: 800, by: 1) {
            // narrow: a section note on its tag's row costs no height now that the tag is as tall as the note, but a line note wraps
            let area = CGSize(width: 200, height: CGFloat(height))
            let withNotes = fitter(song, showNotes: true).layout(in: area, smallest: 14, columns: 1, fit: true)
            let without = fitter(song, showNotes: false).layout(in: area, smallest: 14, columns: 1, fit: true)
            XCTAssertLessThanOrEqual(without.pages.count, withNotes.pages.count, "height \(height)")
            if without.fitsOnePage && withNotes.fitsOnePage { XCTAssertGreaterThanOrEqual(without.size, withNotes.size, "height \(height)") }
            if without.size > withNotes.size || without.pages.count < withNotes.pages.count { grew = true }
        }
        XCTAssertTrue(grew, "at some height hiding the notes lets the text grow or drops a page")
    }

    func testTooLongToFitSplitsIntoPagesAtTheSmallestSize() {
        let song = SampleChurch.songs.first { $0.id == "grace" }!
        let layout = fitter(song).layout(in: CGSize(width: 362, height: 260), smallest: 14, columns: 1, fit: true)
        XCTAssertTrue(layout.isPaged)
        XCTAssertEqual(layout.size, 14)
        XCTAssertEqual(layout.pages.flatMap { $0 }.flatMap { $0 }.reduce(0) { $0 + $1.lines.count }, 12, "all 12 lines are on some page")
    }

    func testFitNeverEnlargesAShortSongPastTheLimitButStillShrinksALongOne() {
        let well = SampleChurch.songs.first { $0.id == "well" }!
        let area = CGSize(width: 362, height: 900)  // a tall iPhone page: room enough for the song at more than 18 pt
        let open = fitter(well).layout(in: area, smallest: 14, columns: 1, fit: true)
        let limited = fitter(well).layout(in: area, smallest: 14, columns: 1, fit: true, largest: 18)
        XCTAssertGreaterThan(open.size, 18, "without a limit a short song fills the screen")
        XCTAssertEqual(limited.size, 18)
        XCTAssertEqual(limited.pages.count, 1)
        XCTAssertEqual(fitter(well).layout(in: area, smallest: 20, columns: 1, fit: true, largest: 18).size, 20, "the smallest size wins over the limit")
        let grace = SampleChurch.songs.first { $0.id == "grace" }!
        let a = fitter(grace).layout(in: Self.iphoneChartArea, smallest: 14, columns: 1, fit: true)
        let b = fitter(grace).layout(in: Self.iphoneChartArea, smallest: 14, columns: 1, fit: true, largest: 18)
        XCTAssertEqual(a, b, "a long song is laid out the same with and without the limit")
    }

    func testFitTurnsOffForAFixedSize() {
        let song = SampleChurch.songs.first { $0.id == "well" }!
        let layout = fitter(song).layout(in: Self.iphoneChartArea, smallest: 14, columns: 0, fit: false, fixedSize: 24)
        XCTAssertEqual(layout.size, 24)
        XCTAssertEqual(layout.pages.count, 1, "a fixed size scrolls instead of paging")
        XCTAssertEqual(layout.columns, 1)
    }

    // MARK: Wrapping (PREB-43: "a chart line that needs a second row breaks between words at any text size and in lyrics-only mode,
    // so "Lord God Almighty!" never shows as "Lord God Al / mighty!" and "adore Thee" never as "a / dore Thee"")

    private static let typeSizes: [(uiKit: UIContentSizeCategory, swiftUI: DynamicTypeSize)] = [
        (.large, .large), (.accessibilityLarge, .accessibility2), (.accessibilityExtraExtraExtraLarge, .accessibility5),
    ]

    private func fitter(_ sections: [ChartSectionModel], lyricsOnly: Bool, _ category: UIContentSizeCategory = .large, scale: CGFloat = 0) -> ChartFitter {
        ChartFitter(
            sections: sections, display: .identity, lyricsOnly: lyricsOnly, traits: UITraitCollection(preferredContentSizeCategory: category),
            displayScale: scale)
    }

    private func measured(_ line: ChartLineModel, _ fitter: ChartFitter, size: CGFloat) -> (pieces: [ChartLinePiece], items: [ChartLineWrap.Item]) {
        let hasChords = !fitter.lyricsOnly && line.hasChords
        let pieces = line.pieces(showingChords: hasChords)
        return (pieces, fitter.wrapItems(pieces, size: size, hasChords: hasChords))
    }

    /// The line's words as the chart places them, one string for each row.
    private func wrappedRows(_ line: ChartLineModel, _ fitter: ChartFitter, size: CGFloat, width: CGFloat) -> [String] {
        let (pieces, items) = measured(line, fitter, size: size)
        var rows: [String] = []
        for (piece, placed) in zip(pieces, ChartLineWrap.place(items, in: width)) {
            if placed.row == rows.count { rows.append("") }
            rows[placed.row] += piece.text
        }
        return rows
    }

    func testAWordWithAChordInsideItMovesToTheNextRowWhole() {
        let line = SampleChurch.songs.first { $0.id == "holy" }!.chart.sections[0].lines[0]
        XCTAssertEqual(line.lyrics, "Holy, holy, holy! Lord God Almighty!", "the hymn's first line")
        for lyricsOnly in [false, true] {
            let fitter = fitter([], lyricsOnly: lyricsOnly)
            let items = measured(line, fitter, size: 20).items
            // One point too narrow for the line, so "Al" would still fit on the first row and "mighty!" would not.
            let wholeLine = ChartLineWrap.place(items, in: .infinity).last!.x + items.last!.width
            XCTAssertEqual(
                wrappedRows(line, fitter, size: 20, width: wholeLine - 1), ["Holy, holy, holy! Lord God ", "Almighty!"], "lyrics only: \(lyricsOnly)")
        }
    }

    func testASyllableBeforeAChordStaysWithItInLyricsOnly() {
        let line = ChartLineModel("[D]Holy, holy, [Bm]holy! [G]All the saints a[D]dore Thee,")
        let fitter = fitter([], lyricsOnly: true)
        let (pieces, items) = measured(line, fitter, size: 20)
        // Room up to the "a" of "adore", where the line used to break.
        let throughA = items[...pieces.firstIndex { $0.text == "a" }!].reduce(0) { $0 + $1.width }
        XCTAssertEqual(wrappedRows(line, fitter, size: 20, width: throughA), ["Holy, holy, holy! All the saints ", "adore Thee,"])
    }

    func testEveryHymnBreaksOnlyBetweenWordsAtEverySizeAndWidth() {
        for song in SampleChurch.songs {
            for line in song.chart.sections.flatMap(\.lines) {
                for lyricsOnly in [false, true] {
                    for typeSize in Self.typeSizes {
                        let fitter = fitter([], lyricsOnly: lyricsOnly, typeSize.uiKit)
                        for size in [14, 20, 30] as [CGFloat] {
                            let items = measured(line, fitter, size: size).items
                            for width in stride(from: CGFloat(200), through: 1000, by: 40) where ChartLineWrap.keepsWordsWhole(items, in: width) {
                                let rows = wrappedRows(line, fitter, size: size, width: width)
                                let context = "\(song.id) \"\(line.lyrics)\" at \(size) pt \(typeSize.uiKit.rawValue), \(width) wide, lyrics only \(lyricsOnly)"
                                XCTAssertEqual(rows.joined(), line.lyrics, "no text is lost: \(context)")
                                for row in rows.dropLast() { XCTAssertEqual(row.last?.isWhitespace, true, "\"\(row)\" ends inside a word: \(context)") }
                            }
                        }
                    }
                }
            }
        }
    }

    /// The open question from PREB-43's origin: how a chord over a syllable wraps when the whole word does not fit a row. It breaks at
    /// the chord mark, with the chord still over its syllable.
    func testAWordWiderThanTheRowBreaksAtItsChordMark() {
        let line = ChartLineModel("Lord God Al[D]mighty!")
        let fitter = fitter([], lyricsOnly: false)
        let (pieces, items) = measured(line, fitter, size: 30)
        // The piece carries where it starts in the line (PLS-112), so it is the place the chord stands when the line is edited.
        XCTAssertEqual(pieces.last, ChartLinePiece(chord: "D", text: "mighty!", startsWord: false, segment: 1, offset: "Lord God Al".count))
        let almighty = items.suffix(2).reduce(0) { $0 + $1.width }
        XCTAssertFalse(ChartLineWrap.keepsWordsWhole(items, in: almighty - 1))
        XCTAssertEqual(wrappedRows(line, fitter, size: 30, width: almighty - 1), ["Lord ", "God ", "Al", "mighty!"])
    }

    /// One segment used to hold "O come, ", so a chord wider than "O " stood over the words after it. Cutting the segment into words
    /// must not open a gap after "O", and a chord still has to clear the chord before it.
    func testAChordWiderThanItsWordStandsOverTheWordsAfterIt() {
        let fitter = fitter([], lyricsOnly: false)
        let (pieces, items) = measured(ChartLineModel("[D/F#]O come, [G]let us adore Him"), fitter, size: 20)
        XCTAssertEqual(pieces[0].text, "O ")
        XCTAssertGreaterThan(items[0].chordWidth, items[0].width, "the chord is wider than \"O \"")
        XCTAssertEqual(ChartLineWrap.place(items, in: .infinity)[1].x, items[0].width, "\"come,\" follows \"O\" with no gap")
        let (_, inWord) = measured(ChartLineModel("[D/F#]a[G]dore Him"), fitter, size: 20)
        XCTAssertEqual(ChartLineWrap.place(inWord, in: .infinity)[1].x, inWord[0].chordWidth, "G clears the wider chord before it")
    }

    /// The songs whose lines the chart is drawn for and measured against the fit: the sample church's, one with chords wider than their
    /// syllables inside words, so the room for a split word's hyphen (issue #1124) is drawn and measured too, and the two with two chords
    /// side by side inside a word, whose hyphen spans both (issue #1143).
    private static let drawnSongs =
        SampleChurch.songs
        + StarterLibrary.songs.filter {
            ["jesus-lives-thy-terrors-now", "praise-ye-the-lord-tis-good-to-raise", "how-shall-the-young-secure-their-hearts"].contains($0.id)
        }

    /// The size SwiftUI lays `view` out at on a screen of `scale`, offered `proposal`. The test simulator's screen is 3x. Given another scale
    /// in the environment, SwiftUI stands the chart's text on that scale's pixels, and only the hosting controller's own answer is rounded
    /// again to the simulator's pixels, so the size is read from inside, from the layout holding the view.
    @MainActor private func drawnSize(_ view: some View, scale: CGFloat, in proposal: CGSize) -> CGSize {
        let laidOut = LaidOutSize()
        _ = UIHostingController(rootView: LaidOutSizeReader(laidOut: laidOut) { view }.environment(\.displayScale, scale)).sizeThatFits(in: proposal)
        return laidOut.size
    }

    /// The fit has to count the rows the chart draws, or a fitted chart runs under the dock. A wrong row count is off by at least a row
    /// of lyrics. At accessibility sizes the 3x measure runs up to 3% either side of SwiftUI's text, so where a line ends within that much
    /// of a row's end the fit may count one row more than the chart draws, never one fewer. The chart is drawn on a 3x screen, as an
    /// iPhone's, and the fit is given that scale.
    @MainActor func testTheFitMeasuresTheRowsTheChartDraws() {
        checkTheFitMeasuresTheRowsTheChartDraws(scale: 3)
    }

    /// The same on a 2x screen, as an iPad's and the iPhone SE's (#1191's follow-up): there the fit measures SwiftUI's own text, so wherever
    /// it tells how a line is drawn, a line it is sure wraps included, its count is the chart's. Before, it measured each face at
    /// UIFontMetrics' 2x size where SwiftUI draws the nearest whole point, and counted a line within 3% of its row's end as wrapped, which
    /// cost iPads and the iPhone SE text sizes and pages.
    @MainActor func testTheFitMeasuresTheRowsTheChartDrawsOnA2xScreen() {
        checkTheFitMeasuresTheRowsTheChartDraws(scale: 2)
    }

    @MainActor private func checkTheFitMeasuresTheRowsTheChartDraws(scale: CGFloat) {
        for song in Self.drawnSongs {
            for line in song.chart.sections.flatMap(\.lines) {
                for lyricsOnly in [false, true] {
                    for typeSize in Self.typeSizes {
                        let section = ChartSectionModel(lines: [line])
                        let fitter = fitter([section], lyricsOnly: lyricsOnly, typeSize.uiKit, scale: scale)
                        for size in [14, 22] as [CGFloat] {
                            let items = measured(line, fitter, size: size).items
                            for width in [300, 400, 560, 770] as [CGFloat] where ChartLineWrap.keepsWordsWhole(items, in: width) {
                                let chart = PLChordChart(sections: [section], lyricsOnly: lyricsOnly, size: size).environment(
                                    \.dynamicTypeSize, typeSize.swiftUI)
                                let drawn = drawnSize(chart, scale: scale, in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
                                let row = UIFontMetrics(forTextStyle: .body).scaledValue(for: size, compatibleWith: fitter.traits)
                                let fitted = fitter.sectionHeight(section, size: size, width: width)
                                let context =
                                    "\(song.id) \"\(line.lyrics)\" at \(size) pt \(typeSize.uiKit.rawValue), \(width) wide, lyrics only \(lyricsOnly), \(scale)x"
                                XCTAssertLessThanOrEqual(drawn, fitted + row * 0.5, context)
                                let fitTells =
                                    BarRow(line, beatsPerBar: fitter.beatsPerBar) != nil || fitter.drawsOnOneRow(line, size: size, width: width) != nil
                                if fitTells, scale < 3 || fitter.sectionHeight(section, size: size, width: width * ChartFitter.measureSpread) == fitted {
                                    XCTAssertEqual(drawn, fitted, accuracy: row * 0.5, context)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// The chart builds only the drawing the fit says a line takes (ChartLayout.lineRows), so the fit's answer has to be what ViewThatFits
    /// would choose from SwiftUI's own measure: one row where the one-row drawing fits the column, wrapped where it does not. Where the
    /// fit's measure cannot tell, it gives no answer and the chart measures the line itself.
    @MainActor func testTheFitTellsHowTheChartDrawsEachLine() {
        checkTheFitTellsHowTheChartDrawsEachLine(scale: 3)
    }

    /// The same on a 2x screen, where the fit measures SwiftUI's own widths (#1191's follow-up): it gives an answer for every column more
    /// than a pixel wider or narrower than the one-row drawing.
    @MainActor func testTheFitTellsHowTheChartDrawsEachLineOnA2xScreen() {
        checkTheFitTellsHowTheChartDrawsEachLine(scale: 2)
    }

    /// Below 3x (#1191's follow-up) SwiftUI draws a flat or sharp in the system font at the chord's unrounded scaled size, so the fit has to measure it there to stay within a pixel of the chart.
    /// The drawn songs hold no flat or sharp chord.
    @MainActor func testTheFitTellsHowTheChartDrawsALineWithFlatAndSharpChordsOnA2xScreen() {
        let lines = [
            "[Eb]Amazing [Bb7]grace how [Bbm]sweet the [F#]sound",
            "[Bb]Lord we [Ab]lift your [C#m7]name on [Eb]high",
            // Each flat adds the same drift, so a row of them shows a font size off by a fraction of a point.
            "[Bb][Eb][Ab][Db][Gb][Bbm][Ebm][Abm][Bb7][Eb7][Ab7][Db7][F#][C#][G#][F#m]",
        ]
        for text in lines {
            checkTheFitTellsHowTheChartDrawsThisLine(ChartLineModel(text), in: "flats", scale: 2)
        }
    }

    @MainActor private func checkTheFitTellsHowTheChartDrawsEachLine(scale: CGFloat) {
        for song in Self.drawnSongs {
            for line in song.chart.sections.flatMap(\.lines) where BarRow(line, beatsPerBar: song.beatsPerBar) == nil {
                checkTheFitTellsHowTheChartDrawsThisLine(line, in: song.id, scale: scale)
            }
        }
    }

    @MainActor private func checkTheFitTellsHowTheChartDrawsThisLine(_ line: ChartLineModel, in songID: String, scale: CGFloat) {
        for lyricsOnly in [false, true] {
            for typeSize in Self.typeSizes {
                let section = ChartSectionModel(lines: [line])
                let fitter = fitter([section], lyricsOnly: lyricsOnly, typeSize.uiKit, scale: scale)
                for size in [14, 22] as [CGFloat] {
                    // The one-row drawing's own width: ViewThatFits takes it where the column is at least this wide.
                    let oneRow = PLChordChart(sections: [section], lyricsOnly: lyricsOnly, size: size, lineRows: [line: true]).fixedSize()
                        .environment(\.dynamicTypeSize, typeSize.swiftUI)
                    let drawn = drawnSize(oneRow, scale: scale, in: CGSize(width: 10_000, height: 10_000)).width
                    let context =
                        "\(songID) \"\(line.lyrics)\" at \(size) pt \(typeSize.uiKit.rawValue), \(drawn) wide, lyrics only \(lyricsOnly), \(scale)x"
                    XCTAssertNotEqual(fitter.drawsOnOneRow(line, size: size, width: drawn), false, "fits one row, but the fit wraps it: " + context)
                    XCTAssertNotEqual(
                        fitter.drawsOnOneRow(line, size: size, width: drawn.nextDown), true,
                        "is wider than the column, but the fit keeps it on one row: " + context)
                    if scale < 3 {
                        let pixels = 2 / scale
                        XCTAssertEqual(fitter.drawsOnOneRow(line, size: size, width: drawn + pixels), true, "two pixels to spare: " + context)
                        XCTAssertEqual(fitter.drawsOnOneRow(line, size: size, width: drawn - pixels), false, "two pixels short: " + context)
                    }
                }
            }
        }
    }

    /// A short chart in an iPad mini's song column at the largest text size has height to spare, so the fit used to grow the text until
    /// "Almighty!" was wider than the column. It stops at the largest size where the word fits.
    func testTheFitKeepsEveryWordNarrowerThanItsColumn() {
        let section = ChartSectionModel(lines: [ChartLineModel("[G]Lord God Al[D]mighty!")])
        let fitter = fitter([section], lyricsOnly: false, .accessibilityExtraExtraExtraLarge)
        let area = CGSize(width: 340, height: 900)
        let layout = fitter.layout(in: area, smallest: 14, columns: 1, fit: true)
        XCTAssertLessThan(layout.size, ChartFitter.largestSize, "height alone would let the text reach its largest size")
        XCTAssertTrue(ChartLineWrap.keepsWordsWhole(measured(section.lines[0], fitter, size: layout.size).items, in: area.width), "at \(layout.size) pt")
        XCTAssertFalse(
            ChartLineWrap.keepsWordsWhole(measured(section.lines[0], fitter, size: layout.size + 1).items, in: area.width),
            "a point larger still fits, at \(layout.size) pt")
    }

    /// PREB-55: "At the largest system text size with the chart at its largest size, the song page fits the screen's width." A+ stops at
    /// 30 pt, where It Is Well's "Whatever" is wider than an iPhone 18 Pro's column at that text size. A size set by hand stops where the
    /// word fits, as a fitted size does, and at the default text size it stays as set.
    func testASetSizeStopsWhereEveryWordFitsItsColumn() {
        let song = SampleChurch.songs.first { $0.id == "well" }!
        let largestText = ChartFitter(
            sections: song.chart.sections, display: .identity, credits: song.credits,
            traits: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        let area = Self.iphoneChartArea
        let layout = largestText.layout(in: area, smallest: 14, columns: 0, fit: false, fixedSize: ChartFitter.largestSize)
        XCTAssertLessThan(layout.size, ChartFitter.largestSize, "the set size would make a word wider than its column")
        func wordsFit(at size: CGFloat) -> Bool {
            song.chart.sections.flatMap(\.lines).allSatisfy { ChartLineWrap.keepsWordsWhole(measured($0, largestText, size: size).items, in: area.width) }
        }
        XCTAssertTrue(wordsFit(at: layout.size), "at \(layout.size) pt")
        XCTAssertFalse(wordsFit(at: layout.size + 1), "a point larger still fits, at \(layout.size) pt")
        XCTAssertEqual(layout.pages.count, 1, "a set size scrolls instead of paging")
        XCTAssertEqual(
            largestText.largestWholeSize(from: ChartFitter.largestSize, smallest: 14, columns: 0, in: area), layout.size,
            "the Display sheet's limit is the size the chart stops at")
        XCTAssertEqual(largestText.layout(in: area, smallest: 14, columns: 0, fit: false, fixedSize: 20).size, 20, "a size that fits stays as set")
        XCTAssertEqual(
            fitter(song).layout(in: area, smallest: 14, columns: 0, fit: false, fixedSize: ChartFitter.largestSize).size, ChartFitter.largestSize,
            "at the default text size the word fits")
        XCTAssertEqual(
            largestText.layout(in: CGSize(width: 150, height: 600), smallest: 20, columns: 0, fit: false, fixedSize: ChartFitter.largestSize).size, 20,
            "never below the smallest size")
    }

    /// PREB-55: where a word is wider than its column even at the smallest size (20 pt at the largest text size, a narrow column), it
    /// wraps inside the column, so the chart cannot make the page wider than the screen, and the fit counts the lines it takes.
    @MainActor func testAWordWiderThanItsColumnWrapsInsideIt() {
        checkAWordWiderThanItsColumnWrapsInsideIt(scale: 3)
    }

    /// The same on a 2x screen, where the fit measures SwiftUI's own text (#1191's follow-up).
    @MainActor func testAWordWiderThanItsColumnWrapsInsideItOnA2xScreen() {
        checkAWordWiderThanItsColumnWrapsInsideIt(scale: 2)
    }

    @MainActor private func checkAWordWiderThanItsColumnWrapsInsideIt(scale: CGFloat) {
        let width: CGFloat = 200
        var wrapped = false
        for song in SampleChurch.songs {
            for line in song.chart.sections.flatMap(\.lines) {
                for lyricsOnly in [false, true] {
                    let section = ChartSectionModel(lines: [line])
                    let fitter = fitter([section], lyricsOnly: lyricsOnly, .accessibilityExtraExtraExtraLarge, scale: scale)
                    wrapped = wrapped || !ChartLineWrap.keepsWordsWhole(measured(line, fitter, size: 20).items, in: width)
                    let chart = PLChordChart(sections: [section], lyricsOnly: lyricsOnly, size: 20).environment(\.dynamicTypeSize, .accessibility5)
                    let drawn = drawnSize(chart, scale: scale, in: CGSize(width: width, height: .greatestFiniteMagnitude))
                    let context = "\(song.id) \"\(line.lyrics)\", lyrics only \(lyricsOnly), \(scale)x"
                    XCTAssertLessThanOrEqual(drawn.width, width, context)
                    let row = UIFontMetrics(forTextStyle: .body).scaledValue(for: 20, compatibleWith: fitter.traits)
                    XCTAssertLessThanOrEqual(drawn.height, fitter.sectionHeight(section, size: 20, width: width) + row * 0.5, context)
                }
            }
        }
        XCTAssertTrue(wrapped, "no word was wider than the column, so this run proved nothing")
    }

    /// PLS-4 piece 2 (stage fits the screen): "a later chorus is shown once", so a repeated chorus costs one line, not a section.
    func testALaterIdenticalChorusBecomesAnAgainLine() {
        let song = SampleChurch.songs.first { $0.id == "well" }!
        let chorus = ChartSectionModel(label: "Chorus", lines: [ChartLineModel("[G]It is [D]well")])
        let sections = [
            song.chart.sections[0], chorus, song.chart.sections[1], chorus, ChartSectionModel(label: "Chorus", lines: [ChartLineModel("[C]Different")]),
        ]
        let collapsed = sections.collapsingRepeats
        XCTAssertEqual(collapsed[1], chorus, "the first chorus stays in full")
        XCTAssertEqual(collapsed[3], ChartSectionModel(repeatOf: "Chorus"))
        XCTAssertEqual(collapsed[4], sections[4], "a chorus with other words is a different section")
        XCTAssertLessThan(
            fitter(collapsed, lyricsOnly: false).sectionHeight(collapsed[3], size: 14, width: 300),
            fitter(sections, lyricsOnly: false).sectionHeight(chorus, size: 14, width: 300) + 1)
    }

    /// PLS-4 piece 2: "three columns on an iPad on its side" at a 14 pt floor, and no more pages than the old two-column fit.
    func testStageFitUsesThreeColumnsOnAnIPadOnItsSideAndNeverNeedsMorePages() {
        let area = CGSize(width: 1194 - 64, height: 834 - 70)
        for song in SampleChurch.songs {
            let f = fitter(song)
            let three = f.layout(in: area, smallest: 14, columns: 0, fit: true, maxColumns: 3)
            let two = f.layout(in: area, smallest: 14, columns: 2, fit: true)
            XCTAssertLessThanOrEqual(three.pages.count, two.pages.count, song.title)
            XCTAssertLessThanOrEqual(three.columns, 3)
            XCTAssertTrue(three.size >= 14)
        }
    }

    // MARK: Two columns by default (PLS-585 part 2)

    private static let bundledSongs = SampleChurch.songs + StarterLibrary.songs

    /// A screen the plan measured: the chart area as the song page or stage mode fits it.
    private struct Screen {
        var name: String
        var area: CGSize
        var stage = false
        /// An iPad's song page enlarges a short song to 30 pt; an iPhone's stops at the app's normal 18 pt.
        var pad = false
    }

    private static let iPhone18Pro = Screen(name: "iPhone 18 Pro song page", area: CGSize(width: 362, height: 567))
    private static let screens = [
        iPhone18Pro,
        Screen(name: "iPhone SE song page", area: CGSize(width: 335, height: 370)),
        Screen(name: "iPhone 18 Pro Max song page", area: CGSize(width: 400, height: 589)),
        Screen(name: "iPhone 18 Pro stage", area: CGSize(width: 362, height: 556), stage: true),
        Screen(name: "iPad Pro 11 upright stage", area: CGSize(width: 770, height: 945), stage: true),
        Screen(name: "iPad Pro 11 song page beside the Library", area: CGSize(width: 397, height: 944), pad: true),
    ]

    private func chartFitter(_ song: Song, _ screen: Screen, _ category: UIContentSizeCategory = .large) -> ChartFitter {
        ChartFitter(
            sections: song.chart.sections, display: .identity, lyricsOnly: false, showNotes: true, credits: screen.stage ? [] : song.credits,
            traits: UITraitCollection(preferredContentSizeCategory: category), beatsPerBar: song.beatsPerBar)
    }

    /// Auto (`columns` 0) or a chosen count, as SongChartPane and StageView fit it.
    private func fit(_ f: ChartFitter, _ screen: Screen, columns: Int = 0, smallest: CGFloat = 14) -> ChartLayout {
        screen.stage
            ? f.layout(in: screen.area, smallest: max(14, smallest), columns: columns, fit: true, maxColumns: 2)
            : f.layout(
                in: screen.area, smallest: smallest, columns: columns, fit: true, pageInset: 30, maxColumns: 3, linesStayWhole: true,
                largest: screen.pad ? ChartFitter.largestSize : ChartFitter.iphoneFitLimit)
    }

    /// PLS-585 (owner: "display 2 columns by default in all devices"; plan item 8): on every measured screen, at the default, the largest
    /// standard and an accessibility text size and at other smallest sizes, Auto never needs more pages than one column, never goes under the
    /// smallest size, and where it takes two or more columns no word breaks at the smallest size.
    func testAutoNeverNeedsMorePagesThanOneColumnAndNeverBreaksAWordOnEveryMeasuredScreen() {
        // It fits every bundled song on every measured screen at five looks, about eleven minutes alone on the gate's Mac with the
        // library's 781 songs, past the 60 seconds gate_unit_tests.sh gives a unit test; xcodebuild rounds this allowance up to whole minutes.
        // At utility priority it yields to a busy Mac: 4 minutes alone, and it ran past 30 minutes beside other tasks' heavy runs, hence the hour.
        executionTimeAllowance = 3600
        let looks: [(UIContentSizeCategory, CGFloat)] = [(.large, 14), (.large, 12), (.large, 20), (.extraExtraExtraLarge, 14), (.accessibilityLarge, 14)]
        // The fits are independent and the measuring cache is locked, so each screen and look fits its songs through `BoundedParallel` (utility priority, at most the core count minus 2;
        // on every core at full priority it froze the Mac): `baseline tests` runs this file four times (three rounds and once alone) inside one hour. A failure is collected with its context and asserted here, on the test's own thread.
        let failures = NSMutableArray()
        for screen in Self.screens {
            for (category, smallest) in looks {
                let songs = Self.bundledSongs
                BoundedParallel.perform(iterations: songs.count) { index in
                    let song = songs[index]
                    let f = chartFitter(song, screen, category)
                    let auto = fit(f, screen, smallest: smallest)
                    let context = "\(song.title), \(screen.name), \(category.rawValue), smallest \(smallest)"
                    var found: [String] = []
                    // One column never takes fewer than one page, so the one-column fit is only needed where Auto takes more.
                    if auto.pages.count > 1 {
                        let one = fit(f, screen, columns: 1, smallest: smallest)
                        if auto.pages.count > one.pages.count {
                            found.append("Auto needs \(auto.pages.count) pages, one column \(one.pages.count): " + context)
                        }
                    }
                    if auto.size < (screen.stage ? max(14, smallest) : smallest) { found.append("size \(auto.size) under the smallest: " + context) }
                    if auto.columns >= 2, !f.keepsWordsWhole(size: max(screen.stage ? 14 : 0, smallest), columns: 2, in: screen.area) {
                        found.append("a word breaks: " + context)
                    }
                    if !found.isEmpty { synchronized(failures) { failures.addObjects(from: found) } }
                }
            }
        }
        XCTAssertEqual(failures.count, 0, failures.componentsJoined(by: "\n"))
    }

    private func synchronized(_ lock: AnyObject, _ body: () -> Void) {
        objc_sync_enter(lock)
        body()
        objc_sync_exit(lock)
    }

    /// The plan's direction on an iPhone 18 Pro song page (it measured 97 of 113 songs in two columns and 257 pages against 297 in one
    /// column; those counts are reported in the proof, not pinned): most songs in two columns, and fewer pages than one column.
    func testAnIPhone18ProSongPageTakesTwoColumnsForMostBundledSongsAndNeedsFewerPages() {
        var two = 0
        var pages = 0
        var onePages = 0
        for song in Self.bundledSongs {
            let f = chartFitter(song, Self.iPhone18Pro)
            let auto = fit(f, Self.iPhone18Pro)
            two += auto.columns == 2 ? 1 : 0
            pages += auto.pages.count
            onePages += fit(f, Self.iPhone18Pro, columns: 1).pages.count
        }
        XCTAssertGreaterThan(two, Self.bundledSongs.count * 3 / 4, "songs in two columns: \(two)")
        XCTAssertLessThan(pages, onePages, "pages in all \(pages) against \(onePages) in one column")
    }

    /// Exception 1, the 7-text-size branch alone: no word is wider than a column, yet two columns would each be under seven text sizes.
    func testAutoKeepsOneColumnWhereTwoColumnsWouldBeUnderSevenTextSizes() {
        let f = ChartFitter(
            sections: [ChartSectionModel(label: "Verse", lines: [ChartLineModel("[G]Go [D]on"), ChartLineModel("[C]Go [G]on")])], display: .identity,
            traits: UITraitCollection(preferredContentSizeCategory: .large))
        let area = CGSize(width: 200, height: 600)
        XCTAssertTrue(f.keepsWordsWhole(size: 14, columns: 2, in: area), "no word breaks, so only the width rule is at work")
        XCTAssertEqual(f.layout(in: area, smallest: 14, columns: 2, fit: true, maxColumns: 3).columns, 2)
        XCTAssertEqual(f.layout(in: area, smallest: 14, columns: 0, fit: true, maxColumns: 3).columns, 1)
    }

    /// Exception 1, the word-break branch alone, on real songs: at 20 pt on an iPhone 18 Pro a column is 159 pt, over seven text sizes (140),
    /// yet some songs have a word that would break there.
    func testAutoKeepsOneColumnWhereARealSongWouldBreakAWord() {
        let screen = Self.iPhone18Pro
        var breaking = 0
        for song in Self.bundledSongs {
            let f = chartFitter(song, screen)
            guard !f.keepsWordsWhole(size: 20, columns: 2, in: screen.area) else { continue }
            breaking += 1
            XCTAssertEqual(fit(f, screen, smallest: 20).columns, 1, song.title)
        }
        XCTAssertGreaterThan(breaking, 0, "a real song with a word wider than half the screen at 20 pt")
    }

    /// Exception 2: one column needs fewer pages than two, on real songs.
    func testAutoKeepsOneColumnWhereItNeedsFewerPages() {
        var found = 0
        for song in Self.bundledSongs {
            let f = chartFitter(song, Self.iPhone18Pro)
            let one = fit(f, Self.iPhone18Pro, columns: 1)
            let two = fit(f, Self.iPhone18Pro, columns: 2)
            guard one.pages.count < two.pages.count else { continue }
            found += 1
            let auto = fit(f, Self.iPhone18Pro)
            XCTAssertEqual(auto.columns, 1, song.title)
            XCTAssertEqual(auto.pages.count, one.pages.count, song.title)
        }
        XCTAssertGreaterThan(found, 0, "a real song that needs fewer pages in one column")
    }

    /// Exception 3: the second column would stay empty, on real songs.
    func testAutoKeepsOneColumnWhereTheSecondWouldStayEmpty() {
        var found = 0
        for song in Self.bundledSongs {
            let f = chartFitter(song, Self.iPhone18Pro)
            let two = fit(f, Self.iPhone18Pro, columns: 2)
            guard two.leavesLaterColumnsEmpty else { continue }
            found += 1
            XCTAssertEqual(fit(f, Self.iPhone18Pro).columns, 1, song.title)
        }
        XCTAssertGreaterThan(found, 0, "a real song whose second column would stay empty")
    }

    /// A short song that already fits one screen in one column is two columns like every other song (the owner's answer to the plan),
    /// unless two columns leave the second empty.
    func testAShortSongThatFitsOneScreenInOneColumnStillTakesTwoColumns() {
        var found = 0
        for song in Self.bundledSongs {
            let f = chartFitter(song, Self.iPhone18Pro)
            let one = fit(f, Self.iPhone18Pro, columns: 1)
            let two = fit(f, Self.iPhone18Pro, columns: 2)
            guard one.pages.count == 1, two.pages.count == 1, !two.leavesLaterColumnsEmpty else { continue }
            found += 1
            XCTAssertEqual(fit(f, Self.iPhone18Pro).columns, 2, song.title)
        }
        XCTAssertGreaterThan(found, 0, "a real song that fits one screen in either count")
    }

    /// Fit to screen off, and a song set to 1 or 2, are untouched: one scrolling column, and the chosen count.
    func testAChosenColumnCountAndFitOffAreKept() {
        let f = fitter(SampleChurch.songs[0])
        let area = Self.iPhone18Pro.area
        XCTAssertEqual(fit(chartFitter(SampleChurch.songs[0], Self.iPhone18Pro), Self.iPhone18Pro, columns: 1).columns, 1)
        XCTAssertEqual(fit(chartFitter(SampleChurch.songs[0], Self.iPhone18Pro), Self.iPhone18Pro, columns: 2).columns, 2)
        XCTAssertEqual(f.layout(in: area, smallest: 14, columns: 0, fit: false, fixedSize: 14, maxColumns: 3).columns, 1)
    }

    /// The drummer's stage page takes one column (stage passes a limit of one), whatever the song is set to.
    func testAOneColumnLimitKeepsTheDrummersPageInOneColumn() {
        let screen = Screen(name: "iPad Pro 11 upright stage", area: CGSize(width: 770, height: 945), stage: true)
        let f = chartFitter(SampleChurch.songs[0], screen)
        XCTAssertEqual(f.layout(in: screen.area, smallest: 14, columns: 0, fit: true, maxColumns: 1).columns, 1)
        XCTAssertEqual(f.layout(in: screen.area, smallest: 14, columns: 2, fit: true, maxColumns: 1).columns, 1)
    }

    /// Three columns stay on a wide screen where they give larger text.
    func testAutoKeepsThreeColumnsOnAWideIPadWhereTheyGiveLargerText() {
        let area = Self.ipadLandscapeChartArea
        let anyThree = Self.bundledSongs.contains { s in
            let f = ChartFitter(
                sections: s.chart.sections, display: .identity, credits: s.credits, traits: UITraitCollection(preferredContentSizeCategory: .large))
            return f.layout(in: area, smallest: 14, columns: 0, fit: true, pageInset: 30, maxColumns: 3, linesStayWhole: true).columns == 3
        }
        XCTAssertTrue(anyThree)
    }

    func testLibrarySearchMatchesTitleArtistAndKey() {
        // the five hymns; the folk songs have their own keys
        let songs = SampleChurch.songs.filter { ["holy", "fount", "vision", "well", "grace"].contains($0.id) }
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "grace") }.map(\.id), ["grace"])
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "heber") }.map(\.id), ["holy"])
        XCTAssertEqual(
            songs.filter { LibraryScreen.matches($0, query: "C") }.map(\.id), ["fount", "well", "grace"], "a key matches the key, a title or an artist")
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "D") }.map(\.id), ["holy", "fount", "vision", "well"])
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "e♭") }.map(\.id), [])
    }

    /// PLS-31 (opening a song from the Library or a setlist waited 2-3 s): a chart too long for one iPhone screen at the smallest size,
    /// shaped like a SongSelect chart (36 lines, 4 chords a line, made-up words), is fitted on every open. Every size from 30 to 14
    /// failed in turn and measured the whole chart again, so the fit took seconds. It must come back in well under a second, with the
    /// same answer: the smallest size, paged.
    func testALongChartFitsAnIPhoneWithoutAWait() {
        let words = ["morning", "river", "lantern", "harbor", "silver", "meadow", "thunder", "candle", "echo", "willow", "ember", "garden"]
        let chords = ["G", "D/F#", "Em7", "Cadd9", "Am7", "Dsus4", "C/E", "Bm"]
        var n = 0
        func line() -> ChartLineModel {
            n += 1
            let text = (0..<4).map { i in "[\(chords[(n + i * 3) % chords.count])]\(words[(n + i) % words.count]) \(words[(n * 3 + i) % words.count]) " }
                .joined()
            return ChartLineModel(text)
        }
        let sections = (1...9).map { i in ChartSectionModel(label: "Verse \(i)", lines: (0..<4).map { _ in line() }) }
        let f = ChartFitter(
            sections: sections, display: .identity, credits: ["Words and music by nobody", "CCLI Song # 0000000"],
            traits: UITraitCollection(preferredContentSizeCategory: .large))
        let start = CFAbsoluteTimeGetCurrent()
        let layout = f.layout(in: Self.iphoneChartArea, smallest: 14, columns: 1, fit: true, tail: Self.readyRow, pageInset: 24)
        let took = CFAbsoluteTimeGetCurrent() - start
        XCTAssertTrue(layout.isPaged)
        XCTAssertEqual(layout.size, 14)
        XCTAssertEqual(layout.pages.flatMap { $0 }.flatMap { $0 }.reduce(0) { $0 + $1.lines.count }, 36, "every line is placed")
        XCTAssertLessThan(took, 0.3, "the fit took \(took) s")
    }

    /// PLS-585 (the captain: make each section visible): the first word of a name sets the colour of its tag, in any capitals; every other name is grey.
    func testTheFirstWordOfASectionNameGivesItsKind() {
        let expected: [(String, SectionKind)] = [
            ("Verse 1", .verse), ("VERSE", .verse), ("Pre-Chorus", .preChorus), ("Pre Chorus 2", .preChorus), ("Chorus 2", .chorus),
            ("refrain", .chorus), ("Bridge", .bridge), ("Intro", .other), ("Prelude", .other), ("Tag", .other), ("", .other),
        ]
        for (name, kind) in expected { XCTAssertEqual(SectionKind(name: name), kind, name) }
    }

    /// PLS-585: a section the fit splits over two columns starts its second part under its name again (a paler tag and "continued"), and the
    /// tag's height counts in every part, so no part of a real song is taller than the column it was packed into.
    func testASplitSectionCarriesItsNameIntoTheNextColumn() {
        let song = SampleChurch.songs.max { $0.chart.sections.map(\.lines.count).max() ?? 0 < $1.chart.sections.map(\.lines.count).max() ?? 0 }!
        let fitter = ChartFitter(
            sections: song.chart.sections.anchoredToChart, display: .identity, credits: [], traits: UITraitCollection(preferredContentSizeCategory: .large))
        var parts: [ChartSectionModel] = []
        for height in stride(from: 240, through: 60, by: -20) where !parts.contains(where: { $0.continues != nil }) {
            parts = fitter.pages(size: 14, count: 2, in: CGSize(width: 700, height: CGFloat(height)), tail: 0).flatMap { $0 }.flatMap { $0 }
        }
        let carried = parts.filter { $0.continues != nil }
        XCTAssertFalse(carried.isEmpty, "the fixture has to split a section")
        for part in carried {
            XCTAssertNil(part.label)
            XCTAssertTrue(parts.contains { $0.label == part.continues }, "the name belongs to a section drawn earlier")
            XCTAssertGreaterThan(
                fitter.sectionHeight(part, size: 14, width: 300), fitter.sectionHeight(ChartSectionModel(lines: part.lines), size: 14, width: 300),
                "the carried tag takes room")
        }
    }

    /// The captain's bug report (iPhone, Auto): "the intro is in the left column alone and it occupied the whole space on the left". A section
    /// that fits a column alone but not under the one before it moved whole and left that column mostly empty. On the iPhone Pro Max,
    /// "Risen and Conquering King" left its Chorus alone in a column 29% full; no column the page fills after may stay under a third full.
    func testAShortSectionDoesNotLeaveItsColumnMostlyEmptyOnAnIPhone() {
        let areas = [CGSize(width: 400, height: 597), CGSize(width: 362, height: 560), CGSize(width: 320, height: 420)]
        let pageInset: CGFloat = 30
        for song in Self.bundledSongs {
            let fitter = ChartFitter(
                sections: song.chart.sections.anchoredToChart, display: .identity, lyricsOnly: false, showNotes: true, credits: song.credits,
                traits: UITraitCollection(preferredContentSizeCategory: .large), beatsPerBar: song.beatsPerBar)
            for area in areas {
                let layout = fitter.layout(
                    in: area, smallest: 14, columns: 0, fit: true, tail: 0, pageInset: pageInset, maxColumns: 3, linesStayWhole: true,
                    largest: ChartFitter.iphoneFitLimit)
                guard layout.pages.count > 1, let columnCount = layout.pages.first?.count, columnCount > 1 else { continue }
                let width = fitter.columnWidth(layout.size, count: columnCount, in: CGSize(width: area.width, height: area.height - pageInset))
                let gap = layout.size * ChartSpacing.section
                let height = (area.height - pageInset) * ChartFitter.slack
                for page in layout.pages {
                    for (i, column) in page.enumerated() where i < page.count - 1 && !(page[i + 1].isEmpty) {
                        let used = column.enumerated().reduce(CGFloat(0)) {
                            $0 + ($1.offset > 0 ? gap : 0) + fitter.sectionHeight($1.element, size: layout.size, width: width)
                        }
                        XCTAssertGreaterThanOrEqual(
                            used, height / 3,
                            "\(song.title) at \(area): a column holds \(column.compactMap(\.label)) alone, \(Int(used)) of \(Int(height)) pt, and the next column starts \(page[i + 1].first?.label ?? "-")"
                        )
                    }
                }
            }
        }
    }

    /// Review of the fix: the split goes only into a column with a next one on the same page. A page turn never cuts a section that fits a column,
    /// so in one column a section is split only where it is taller than the column.
    func testASectionThatFitsAColumnIsNeverSplitAcrossAPageTurn() {
        let area = CGSize(width: 362, height: 420)
        for song in Self.bundledSongs {
            let fitter = ChartFitter(
                sections: song.chart.sections.anchoredToChart, display: .identity, lyricsOnly: false, showNotes: true, credits: song.credits,
                traits: UITraitCollection(preferredContentSizeCategory: .large), beatsPerBar: song.beatsPerBar)
            let width = fitter.columnWidth(14, count: 1, in: area)
            let height = area.height * ChartFitter.slack
            // The last page's column is shorter by the credits, and a section split there was split before this fix too.
            let parts = fitter.pages(size: 14, count: 1, in: area, tail: 0).dropLast().flatMap { $0 }.flatMap { $0 }
            for part in parts where part.continues != nil {
                let whole = song.chart.sections.anchoredToChart.first { $0.label == part.continues }
                XCTAssertGreaterThan(
                    whole.map { fitter.sectionHeight($0, size: 14, width: width) } ?? .infinity, height,
                    "\(song.title): \(part.continues ?? "") fits a column but was split across a page")
            }
        }
    }

    /// PLS-585: a repeat's tag, sign and word stand on one row where the column holds them, and the word goes under the tag where it does not
    /// (an iPad's column at 48 pt), so the fit counts the taller row.
    func testARepeatRowWrapsUnderItsTagInANarrowColumn() {
        let fitter = ChartFitter(sections: [], display: .identity, credits: [], traits: UITraitCollection(preferredContentSizeCategory: .large))
        let repeatRow = ChartSectionModel(repeatOf: "Verse 1")
        let wide = fitter.sectionHeight(repeatRow, size: 48, width: 700)
        let narrow = fitter.sectionHeight(repeatRow, size: 48, width: 330)
        XCTAssertGreaterThan(narrow, wide, "the words stand under the tag in a column of 330 pt at 48 pt")
        XCTAssertEqual(fitter.sectionHeight(repeatRow, size: 14, width: 330), fitter.sectionHeight(repeatRow, size: 14, width: 700), "one row at 14 pt")
    }

    /// PLS-585: a section name never wraps, so a name wider than its column counts as a word that breaks and the fit takes a smaller size.
    func testASectionNameWiderThanItsColumnShrinksTheText() {
        let song = SampleChurch.songs[0]
        let long = ChartSectionModel(label: "Chorus (key change, all in)", lines: Array(song.chart.sections[0].lines.prefix(2)))
        let fitter = ChartFitter(sections: [long], display: .identity, credits: [], traits: UITraitCollection(preferredContentSizeCategory: .large))
        let area = CGSize(width: 362, height: 900)
        XCTAssertTrue(fitter.fits(size: 14, columns: 1, in: area))
        XCTAssertFalse(fitter.fits(size: 30, columns: 1, in: area), "the tag is wider than the column at 30 pt")
    }
}

/// What `LaidOutSizeReader` read.
private final class LaidOutSize {
    var size: CGSize = .zero
}

/// Holds one view and keeps the size SwiftUI lays it out at (ChartFitTests.drawnSize).
private struct LaidOutSizeReader: Layout {
    let laidOut: LaidOutSize

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        laidOut.size = subviews[0].sizeThatFits(proposal)
        return laidOut.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
