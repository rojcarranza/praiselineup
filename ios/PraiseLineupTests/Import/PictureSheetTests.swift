// The kernel's own task port, a C variable that is set once, has no concurrency marking.
@preconcurrency import Darwin
import PDFKit
import UIKit
import XCTest
import os

@testable import ChordKit
@testable import PraiseLineup

final class PictureSheetTests: XCTestCase {
    static let hosanna = [
        "Em G Am Bm", "Em G Am Bm G", "G", "Em", "Em Am", "D Em", "G", "Em", "Em Am D", "G/B C D Em", "C D", "G/B C D Em", "C D Em", "G", "Em", "Em Am", "D",
        "G", "Em",
        "Em Am", "D", "G/B C D Em", "C D", "G/B C D Em", "C D Em", "Em G Am Bm", "Em G Am Bm", "C D", "G Em", "C D", "Em", "C", "D", "G Em", "C D", "C D Em G",
        "C D Em G", "C D", "G Em",
        "C D", "Em G", "C", "D", "G Em", "C D", "C D", "Em G", "C D", "Em G", "C D", "Em G", "C D", "Em G C D G",
    ]
    static let cross = [
        "C", "F Am Gsus G", "C C/E", "Dm7 G F/A G/B", "C C/E", "F C/E Dm C G", "C C/E Am A/C#", "Dm7 Gsus G F/A G/B", "C Am", "Dm7", "Gsus F/G C C/E",
        "F Dm7 C Am7", "Dm7 Gsus C",
        "C C/E", "F Dm Gsus G", "C C/E", "Dm G C", "Am C/E G/B A/C#", "Dm G F G", "C Am", "A/C# Dm7", "Dm Dm/C# Dm7", "F/G C C7", "F Dm7", "C Am7",
        "Gsus F/A G/B", "Dm7", "F", "C", "G Dm", "C/E F C", "G Dm F",
    ]

    /// Chords read against the chords read by eye off the page: how many are right, and which are not on the page.
    private func score(_ c: ImportCandidate, truth: [String]) -> (right: Int, total: Int, wrong: [String]) {
        let found = c.song?.chart.sections.flatMap { $0.lines.flatMap { $0.segments.compactMap(\.chord) } } ?? []
        var truthCounts: [String: Int] = [:]
        var foundCounts: [String: Int] = [:]
        for t in truth.flatMap({ $0.split(separator: " ").map(String.init) }) { truthCounts[t, default: 0] += 1 }
        for f in found { foundCounts[f, default: 0] += 1 }
        let right = truthCounts.reduce(0) { $0 + min($1.value, foundCounts[$1.key] ?? 0) }
        let wrong = foundCounts.flatMap { Array(repeating: $0.key, count: max(0, $0.value - (truthCounts[$0.key] ?? 0))) }
        return (right, truthCounts.values.reduce(0, +), wrong)
    }

    /// PLS-35 done-when 4: the typed sheet saved as pictures becomes one song with its 11 sections, at least 116 of 118 chords, none wrong.
    func testTheTypedChordSheetSavedAsPicturesReadsAsOneSongWithNoWrongChord() throws {
        let url = try RealSheets.notSongSelectSheet("hosanna acoustic chords.pdf")
        let c = RealSheets.candidate(for: url)
        XCTAssertTrue(c.isComplete, c.problems.joined(separator: ", "))
        XCTAssertEqual(c.song?.chart.sections.count, 11)
        let result = score(c, truth: Self.hosanna)
        XCTAssertGreaterThanOrEqual(result.right, 116)
        XCTAssertEqual(result.wrong, [], "a chord that is not on the sheet is worse than a missing one")
        XCTAssertNotNil(c.picture, "a picture song opens on the check page")
    }

    /// Intent (PLS-367): importing the scanned Hosanna sheet gives a chart whose lyric lines keep the spaces between words. The sheet
    /// has no text layer, so its words are what the picture reader read; a word on the chart that the reader never read is two or
    /// more of its words run together. The failure names a line by its number and the joined word by its length, never the words.
    func testTheScannedSheetsLyricLinesKeepTheSpacesBetweenWords() throws {
        let url = try RealSheets.notSongSelectSheet("hosanna acoustic chords.pdf")
        let pages = try readPages(of: url)
        let read = Set(pages.flatMap { $0.lines.flatMap { $0.text.split(separator: " ").map(String.init) } })
        let chart = try XCTUnwrap(PictureSheet.chart(pages: pages, previews: []))
        let lyrics = chart.sections.flatMap(\.lines).map(\.lyrics).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        XCTAssertFalse(lyrics.isEmpty, "the sheet's lyric lines are on the chart")
        let joined = lyrics.enumerated().flatMap { number, line in
            line.split(separator: " ").filter { !read.contains(String($0)) }.map { "lyric line \(number + 1): a word of \($0.count) letters" }
        }
        XCTAssertEqual(joined, [], "words the reader read apart are run together on the chart")
    }

    /// Intent (issue #373): importing the scanned Hosanna sheet gives a chart whose title is the sheet's whole heading line and whose
    /// sections hold no word cut from that heading. The heading runs across both columns of the first page; the heading line is
    /// every word the reader read on the page's top row, left to right.
    func testTheScannedSheetsTitleIsItsWholeHeadingLine() throws {
        let url = try RealSheets.notSongSelectSheet("hosanna acoustic chords.pdf")
        let pages = try readPages(of: url)
        let top = try XCTUnwrap(pages[0].lines.min { $0.minY < $1.minY })
        let heading = pages[0].lines.filter { ($0.minY + $0.maxY) / 2 > top.minY && ($0.minY + $0.maxY) / 2 < top.maxY }
            .sorted { $0.minX < $1.minX }.flatMap { $0.text.split(separator: " ") }.joined(separator: " ")
        let chart = try XCTUnwrap(PictureSheet.chart(pages: pages, previews: []))
        XCTAssertEqual(chart.title, heading, "the title is the whole heading line")
        // A lyric line that is some of the heading's words in the heading's order is a piece cut from the heading.
        let pieces = chart.sections.flatMap(\.lines).enumerated().compactMap { number, line -> String? in
            let words = line.lyrics.split(separator: " ")
            guard !words.isEmpty, " \(heading) ".contains(" \(words.joined(separator: " ")) ") else { return nil }
            return "chart line \(number + 1) is \(words.count) of the heading's words"
        }
        XCTAssertEqual(pieces, [], "words cut from the heading are in the chart's sections")
    }

    /// A picture-only PDF's pages as the picture reader reads them, before the chart is built from them.
    private func readPages(of url: URL) throws -> [(lines: [PictureSheet.Line], size: CGSize)] {
        let document = try XCTUnwrap(PDFDocument(url: url))
        return try (0..<document.pageCount).map { index in
            let image = try XCTUnwrap(document.page(at: index).flatMap(PictureSheet.render))
            return (try XCTUnwrap(PictureSheet.readLines(image)), CGSize(width: image.width, height: image.height))
        }
    }

    /// PLS-35, the captain's answer "Pages scanned together are one song (hosanna's two pages → one song)": the typed sheet's two pages,
    /// handed over as the camera hands over a scan, are read as one song with its 11 sections and chords and open on the check page with both pages.
    func testPagesScannedTogetherAreReadAsOneSong() throws {
        let url = try RealSheets.notSongSelectSheet("hosanna acoustic chords.pdf")
        let pages = DocumentScanner.standInScan([url])
        XCTAssertEqual(pages.count, 2)
        var counted: [Int] = []
        let c = SongImport.candidate(scan: pages, name: "Scanned sheet") { counted.append($0) }
        XCTAssertEqual(counted, [1, 2], "the reading overlay counts the pages as they are read")
        XCTAssertTrue(c.isComplete, c.problems.joined(separator: ", "))
        XCTAssertEqual(c.song?.chart.sections.count, 11, "the second page's sections follow the first page's in one song")
        let result = score(c, truth: Self.hosanna)
        XCTAssertGreaterThanOrEqual(result.right, 116)
        XCTAssertEqual(result.wrong, [], "a chord that is not on the sheet is worse than a missing one")
        XCTAssertEqual(c.picture?.pages.count, 2, "the check page shows every scanned page")
        let review = SongImport.review([c], existing: [])
        XCTAssertEqual(review.songs.count, 1)
        XCTAssertEqual(review.pictureSongs.count, 1, "a scanned song opens on the check page")
    }

    /// Intent (issue #1564: importing a 20-page scanned PDF stays well below the memory an iPhone allows an app, with the same chords
    /// read): each page is drawn as a picture of about 31 MB, so an import that keeps the pages it has read runs a long scan into the limit.
    /// The text reader needs hundreds of MB for one page, so the long scan is held against a scan of one page.
    func testALongScannedPDFTakesLittleMoreMemoryThanOnePage() throws {
        try SlowTests.imports.skipUnlessAsked()
        try XCTSkipIf(ThreadSanitizer.isOn, "the sanitizer's own records of the pages read count as the app's memory")
        // Reading nine pages takes about 45 seconds, and gate_unit_tests.sh gives a unit test 60.
        executionTimeAllowance = 600
        let pages = 8
        let one = try importedScan(pages: 1)
        let long = try importedScan(pages: pages)
        XCTAssertEqual(one.candidate.chordCount, 6)
        XCTAssertEqual(long.candidate.chordCount, 6 * pages, "every page's chords are on the chart")
        let drawnPage = 2448 * 3168 * 4
        XCTAssertLessThan(
            long.peak - one.peak, drawnPage * (pages - 1) / 2,
            "\(pages) pages took \(long.peak / 1_000_000) MB at once, one page \(one.peak / 1_000_000) MB")
    }

    /// A scan of `pages` pages imported as from Files, and the most memory the app held at once meanwhile.
    private func importedScan(pages: Int) throws -> (candidate: ImportCandidate, peak: Int) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)-scan.pdf")
        let picture = ImportSampleFiles.image
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).writePDF(to: url) { context in
            for _ in 0..<pages {
                context.beginPage()
                picture.draw(in: CGRect(x: 0, y: 0, width: 612, height: 459))
            }
        }
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        let peak = OSAllocatedUnfairLock(initialState: 0)
        let sampler = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "footprint", qos: .userInteractive))
        sampler.schedule(deadline: .now(), repeating: .milliseconds(10))
        sampler.setEventHandler { peak.withLock { $0 = max($0, footprint()) } }
        sampler.activate()
        defer { sampler.cancel() }
        let candidate = try XCTUnwrap(SongImport.read([url]).first)
        XCTAssertTrue(candidate.isComplete, candidate.problems.joined(separator: ", "))
        return (candidate, peak.withLock { $0 })
    }

    /// Intent (PRD 6.1 B: the review "names any file the app could not read fully, which is never saved with chords missing"):
    /// a scan with no chords on it, such as the wrong side of the paper, is named in the review and never saved.
    func testAScanWithNoChordsIsNamedAndNeverSaved() throws {
        let blank = UIGraphicsImageRenderer(size: CGSize(width: 1240, height: 1754)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1240, height: 1754))
        }
        let c = SongImport.candidate(scan: [try XCTUnwrap(DocumentScanner.upright(blank))], name: "Scanned sheet")
        XCTAssertNil(c.song)
        XCTAssertFalse(c.problems.isEmpty)
        let review = SongImport.review([c], existing: [])
        XCTAssertTrue(review.newSongs.isEmpty)
        XCTAssertEqual(review.unreadable.count, 1)
    }

    /// PLS-35 done-when 5: the handwritten photo keeps its columns and sections apart and no chord is invented. The target of 44 of 88 is met
    /// by the reader on a Mac (48); the simulator's recogniser reads fewer handwritten chords, so here the floor is lower.
    func testThePhotoWithHandwrittenChordsReadsWithoutInventingChords() throws {
        let url = try RealSheets.notSongSelectSheet("At The Cross (+ Love ran red, C. Tomlin).pdf")
        let c = RealSheets.candidate(for: url)
        let result = score(c, truth: Self.cross)
        XCTAssertGreaterThanOrEqual(result.right, 15)
        XCTAssertLessThanOrEqual(result.wrong.count, 1)
        XCTAssertGreaterThanOrEqual(c.song?.chart.sections.count ?? 0, 4)
    }

    /// The user's ask "support picture with chords and lyrics": a photo from Photos arrives as data, is read in memory, and opens on the check page.
    func testAPhotoFromPhotosIsReadFromMemoryAndOpensOnTheCheckPage() throws {
        let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)
        let bounds = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let image = UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            var y: CGFloat = 60
            for line in ["G         D         Em", "Amazing grace how sweet", "C         G", "That saved a wretch"] {
                (line as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                y += 70
            }
        }
        let candidate = SongImport.candidate(photo: try XCTUnwrap(image.pngData()), name: "Photo 1")
        XCTAssertTrue(candidate.isComplete, candidate.problems.joined(separator: ", "))
        XCTAssertEqual(candidate.song?.chart.chords.prefix(3), ["G", "D", "Em"])
        XCTAssertFalse(candidate.picture?.pages.isEmpty ?? true, "the check page has the picture to show")
        let review = SongImport.review([candidate], existing: [])
        XCTAssertEqual(review.pictureSongs.count, 1)
        XCTAssertEqual(review.newSongs.count, 1)

        let none = SongImport.candidate(photo: Data("not a picture".utf8), name: "Photo 2")
        XCTAssertNil(none.song)
        XCTAssertFalse(none.problems.isEmpty, "a photo that cannot be read is named, never saved")
    }

    /// Intent (PLS-35, the picture reader reads small and handwritten chords): in handwritten and low-resolution chord rows a bar read
    /// for a slash, glued chords and a capital M are read as the chord meant; a token with no single reading is left as it is.
    func testChordRowMisreadsAreRepairedOnlyWhenOneReadingFits() {
        XCTAssertEqual(PictureSheet.repairedToken("FIA"), ["F/A"])
        XCTAssertEqual(PictureSheet.repairedToken("CDG"), ["C", "D", "G"])
        XCTAssertEqual(PictureSheet.repairedToken("DM"), ["Dm"])
        XCTAssertEqual(PictureSheet.repairedToken("CM7"), ["CM7"])
        XCTAssertEqual(PictureSheet.repairedToken("G/B"), ["G/B"])
        XCTAssertEqual(PictureSheet.repairedToken("hello"), ["hello"])
    }

    /// Intent (PLS-35, every picture song opens on a check page with its unsure chords marked): the check page marks the chords the
    /// reader was unsure of, counted in reading order.
    func testTheCheckPageMarksTheUnsureChordsInReadingOrder() {
        let chart = ChordPro.parse("{title: T}\n[G]one [D]two\n[Em]three")
        let sections = PictureCheckChart.sections(of: chart, unsure: [1])
        XCTAssertEqual(sections.flatMap(\.lines).count, 2)
        let marked = sections[0].lines[0].chords!.runs.filter { $0.backgroundColor != nil }.map { String(sections[0].lines[0].chords!.characters[$0.range]) }
        XCTAssertEqual(marked, ["D"])
        XCTAssertTrue(sections[0].lines[1].chords!.runs.allSatisfy { $0.backgroundColor == nil })
    }
}

/// The app's memory in bytes as iOS counts it against the app's limit; the resident size also holds memory iOS can take back.
private func footprint() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { info in
        info.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
    }
    precondition(status == KERN_SUCCESS)
    return Int(info.phys_footprint)
}
