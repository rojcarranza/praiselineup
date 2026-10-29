import XCTest
import UIKit
@testable import PraiseEverywhere

/// Intent (PRE-9 piece 2, done when): "each hymn fits one iPad screen held sideways at 14 pt and hiding notes reruns the fit".
/// The chart area is an 11-inch iPad in landscape (1194 × 834 pt) less the nav bar, song header, Mark ready row and dock.
final class ChartFitTests: XCTestCase {
    /// Screen less the status and navigation bars, the song header and the dock; the Mark ready row is the fitter's tail.
    static let ipadLandscapeChartArea = CGSize(width: 1194 - 64, height: 834 - 24 - 50 - 90 - 74)
    static let iphoneChartArea = CGSize(width: 402 - 40, height: 874 - 100 - 90 - 74)
    static let readyRow: CGFloat = 76

    private func fitter(_ song: Song, showNotes: Bool = true, lyricsOnly: Bool = false) -> ChartFitter {
        ChartFitter(sections: song.chart.sections, display: .identity, lyricsOnly: lyricsOnly, showNotes: showNotes, credits: song.credits,
                    traits: UITraitCollection(preferredContentSizeCategory: .large))
    }

    func testEveryHymnFitsOneIPadLandscapeScreenAtFourteenPoints() {
        for song in SampleChurch.songs {
            let layout = fitter(song).layout(in: Self.ipadLandscapeChartArea, smallest: 14, columns: 0, fit: true, tail: Self.readyRow)
            XCTAssertTrue(layout.fitsOnePage, "\(song.title) needs \(layout.pages.count) pages at \(layout.size) pt")
            XCTAssertGreaterThanOrEqual(layout.size, 14, "\(song.title) never goes below the smallest size")
            XCTAssertEqual(layout.pages[0].flatMap { $0 }.reduce(0) { $0 + $1.lines.count }, song.chart.sections.reduce(0) { $0 + $1.lines.count },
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
                        XCTAssertLessThanOrEqual(drawn, area.height,
                                                 "\(song.title) in \(Int(area.width))×\(Int(area.height)), columns \(columns), page \(i + 1) of \(layout.pages.count) at \(layout.size) pt")
                    }
                }
            }
        }
    }

    func testHidingNotesRerunsTheFitAndCanGrowTheText() {
        let song = SampleChurch.songs.first { $0.id == "grace" }!
        let verse1 = song.chart.sections[0]
        XCTAssertLessThan(fitter(song, showNotes: false).sectionHeight(verse1, size: 14, width: 200),
                          fitter(song, showNotes: true).sectionHeight(verse1, size: 14, width: 200), "the note chip takes room on its line")
        var grew = false
        for height in stride(from: 300, through: 800, by: 10) {
            let area = CGSize(width: 362, height: CGFloat(height))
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

    func testFitTurnsOffForAFixedSize() {
        let song = SampleChurch.songs.first { $0.id == "well" }!
        let layout = fitter(song).layout(in: Self.iphoneChartArea, smallest: 14, columns: 0, fit: false, fixedSize: 24)
        XCTAssertEqual(layout.size, 24)
        XCTAssertEqual(layout.pages.count, 1, "a fixed size scrolls instead of paging")
        XCTAssertEqual(layout.columns, 1)
    }

    func testLibrarySearchMatchesTitleArtistAndKey() {
        let songs = SampleChurch.songs
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "grace") }.map(\.id), ["grace"])
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "heber") }.map(\.id), ["holy"])
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "C") }.map(\.id), ["fount", "well", "grace"], "a key matches the key, a title or an artist")
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "D") }.map(\.id), ["holy", "fount", "vision", "well"])
        XCTAssertEqual(songs.filter { LibraryScreen.matches($0, query: "e♭") }.map(\.id), [])
    }
}
