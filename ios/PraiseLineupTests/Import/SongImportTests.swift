// the import against the church's SongSelect folder read in place (the folder read several files at once giving each
// file as it reads alone, counted in order; `PL_WORSHIP_CHORDS` overrides its path; skipped where it is absent;
// `RealSheets.swift` reads each real sheet and folder once per test run and shares the reading, so the suite stays
// fast)

import PDFKit
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (PRE-9 piece 5, done when): "a test on this Mac reads all 193 files in the Worship Chords folder where they are, without
/// copying them (skipped elsewhere)"; each SongSelect file becomes a chart with title, key, sections, chords, copyright and CCLI
/// number; both footer languages read; the whole folder gives one song per CCLI number and importing again adds none; a file the
/// app cannot read fully is named in the review list, never saved with chords missing; an imported ChordPro file keeps title,
/// writers, copyright and CCLI number. The folder held 193 files when the import was built and the church keeps adding sheets to it,
/// so the tests name the five files that are not complete SongSelect charts and hold every other file, however many, to the full rule.
private typealias PlatformFontForTests = UIFont

@MainActor
final class SongImportTests: XCTestCase {
    static let folder = RealSheets.worshipChords

    /// The folder's files without SongSelect's key line and footer: two other chord sheets with no CCLI number, and one that does
    /// not read in full.
    static let notSongSelectLayout = ["God So Loved-chords-D.pdf.pdf 2.pdf", "We+Worship+You A.pdf", "thank-you-for-loving-me-E.pdf"]
    /// SongSelect sheets with a picture for a body: no chart to read from the text.
    static let pictureBodies = ["I Thank God-chords-G.pdf", "Made For More chords.pdf"]
    /// The sheets with no CCLI footer or key line that read as any other chord sheet, each its own song.
    static let otherChordSheets = ["God So Loved-chords-D.pdf.pdf 2.pdf", "We+Worship+You A.pdf"]
    /// Every file of the folder that is not a complete SongSelect chart.
    static var notCompleteSongSelect: [String] { (notSongSelectLayout + pictureBodies).sorted() }

    private func worshipChordsFiles() throws -> [URL] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path), !names.isEmpty else {
            throw XCTSkip("The Worship Chords folder is not on this computer (\(Self.folder.path))")
        }
        return names.filter { $0.lowercased().hasSuffix(".pdf") }.sorted().map { Self.folder.appendingPathComponent($0) }
    }

    private func makeStore() -> ChurchStore {
        ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)"))
    }

    func testEverySongSelectFileInPlaceBecomesACompleteChart() throws {
        let files = try worshipChordsFiles()
        XCTAssertGreaterThanOrEqual(files.count, 193, "every file of the folder is read where it is")
        var languages = Set<String>()
        var noLayout: [String] = []
        var incomplete: [String] = []
        for file in files {
            let reading = RealSheets.reading(of: file)
            if !reading.isSongSelectLayout { noLayout.append(reading.fileName) }
            if let language = reading.footerLanguage { languages.insert(language) }
            guard reading.isComplete, reading.isSongSelectLayout else {
                incomplete.append(reading.fileName)
                continue
            }
            XCTAssertNotNil(reading.title, reading.fileName)
            XCTAssertNotNil(reading.writtenKey, reading.fileName)
            XCTAssertNotNil(reading.ccliNumber, reading.fileName)
            XCTAssertFalse(reading.copyright.isEmpty, reading.fileName)
            XCTAssertFalse(reading.sections.isEmpty, reading.fileName)
            XCTAssertGreaterThan(reading.chordCount, 0, reading.fileName)
            // Every chord sits over the syllable the sheet drew at its left edge, never inside an unbroken word.
            XCTAssertEqual(reading.chordsInsideWords, 0, "\(reading.fileName): a chord landed inside a word")
        }
        XCTAssertEqual(noLayout.sorted(), Self.notSongSelectLayout.sorted(), "only these lack SongSelect's key line and footer")
        XCTAssertEqual(incomplete.sorted(), Self.notCompleteSongSelect, "every other file is a complete chart")
        XCTAssertEqual(languages, ["en", "nl"], "CCLI Song # and CCLI Lied # footers both read")
    }

    func testImportingTheWholeFolderGivesOneSongPerCCLINumberAndImportingAgainAddsNone() throws {
        let files = try worshipChordsFiles()
        let store = makeStore()
        let before = store.songs.count
        // Read now, not from RealSheets' copy: the church adds sheets to the folder while the suite runs, and a copy an earlier test
        // read would not match the files listed just above.
        let candidates = SongImport.read([Self.folder])
        XCTAssertEqual(candidates.count, files.count)
        let review = SongImport.review(candidates, existing: store.songs)
        // One song per CCLI number the complete SongSelect sheets print, and one for each other chord sheet.
        let numbers = Set(files.map(RealSheets.reading(of:)).filter { $0.isComplete && $0.isSongSelectLayout }.compactMap(\.ccliNumber))
        XCTAssertEqual(Set(review.songs.map(\.song.id).filter { $0.hasPrefix("ccli-") }), Set(numbers.map { "ccli-\($0)" }), "one song per CCLI number")
        XCTAssertEqual(
            review.songs.filter { !$0.song.id.hasPrefix("ccli-") }.flatMap(\.files).sorted(), Self.otherChordSheets.sorted(),
            "the sheets with no CCLI footer or key line read as any other chord sheet")
        let songCount = numbers.count + Self.otherChordSheets.count
        XCTAssertEqual(review.songs.count, songCount)
        XCTAssertEqual(Set(review.songs.map(\.song.id)).count, songCount)
        XCTAssertEqual(
            review.unreadable.map(\.fileName).sorted(), Self.notCompleteSongSelect.filter { !Self.otherChordSheets.contains($0) },
            "named in the review list, never saved")
        XCTAssertEqual(review.alreadyCount, 0)
        XCTAssertTrue(review.songs.contains { $0.otherKeys.count >= 1 && $0.files.count >= 2 }, "several keys of one song become one song")
        for song in review.newSongs where song.id.hasPrefix("ccli-") {
            XCTAssertTrue((KeyNames.all + KeyNames.minor).contains(song.key), "\(song.title): \(song.key) is one of the design's major or minor keys")
            XCTAssertFalse(song.chart.chords.isEmpty, song.title)
            XCTAssertTrue(song.credits.contains { $0.hasPrefix("CCLI Song #") }, song.title)
        }
        for song in review.newSongs { store.add(song) }
        XCTAssertEqual(store.songs.count, before + songCount)
        // Importing again reads the files again, so a sheet read differently the second time would show here as a new song.
        let again = SongImport.review(SongImport.read([Self.folder]), existing: store.songs)
        XCTAssertEqual(again.alreadyCount, songCount, "every song is already in the library")
        XCTAssertTrue(again.newSongs.isEmpty, "importing again adds none")
        for song in again.newSongs { store.add(song) }
        XCTAssertEqual(store.songs.count, before + songCount)
    }

    /// Intent (issue #90): "importing a folder reads several files at once ... every file is read exactly as it is today and listed in
    /// the same order, and the overlay's Reading N of M count still goes up one file at a time, in order." One reader is today's
    /// reading, one file after another.
    func testReadingAFolderSeveralFilesAtOnceGivesEachFileAsReadingThemOneAtATimeAndCountsThemInOrder() throws {
        let files = try worshipChordsFiles()
        XCTAssertGreaterThan(SongImport.readers, 1, "a folder is read several files at once")
        let counts = Counts()
        let together = SongImport.read([Self.folder]) { done, total in counts.hear(done, total) }
        let oneAtATime = SongImport.read([Self.folder], readers: 1)
        XCTAssertEqual(together.count, files.count)
        XCTAssertEqual(together.map(\.fileName), oneAtATime.map(\.fileName), "the files are listed in the same order")
        for (read, alone) in zip(together, oneAtATime) {
            // A picture's check page has an id of its own on every reading; what it shows is its pages and the unsure chords.
            XCTAssertEqual(read.picture?.pages.count, alone.picture?.pages.count, read.fileName)
            XCTAssertEqual(read.picture?.unsureChords, alone.picture?.unsureChords, read.fileName)
            var (read, alone) = (read, alone)
            (read.picture, alone.picture) = (nil, nil)
            XCTAssertEqual(read, alone, "\(read.fileName) reads as it does on its own")
        }
        XCTAssertEqual(counts.heard.map(\.done), Array(1...files.count), "each file counted once, in order")
        XCTAssertEqual(Set(counts.heard.map(\.total)), [files.count])
    }

    // PREB-69: importing again after sync must not save a second copy; a synced song has a UUID id, so its CCLI number is what matches.
    private func syncedDTO(id: UUID, title: String, ccli: String) -> SongDTO {
        SongDTO(
            id: id, starter: false, title: title, artist: "", writers: "Test Writer", copyright: "© Test", publisher: "", ccliSongNumber: ccli,
            chordpro: "{title: \(title)}\n{key: C}\n[C]Words", key: "C", tempo: 80, timeSignature: "4/4", stageNote: "", feel: "",
            countIn: true, archived: false, version: 1, deletedAt: nil)
    }

    func testAFolderSongAlreadySyncedUnderAServerIDIsReportedAsInTheLibraryAndSavedOnce() throws {
        _ = try worshipChordsFiles()
        let store = makeStore()
        let before = store.songs.count
        store.mutate { $0.upsertSong(syncedDTO(id: UUID(), title: "Alleluia", ccli: "7269101")) }
        XCTAssertEqual(store.songs.count, before + 1)
        let songCount = SongImport.review(RealSheets.imported(Self.folder), existing: []).songs.count
        let review = SongImport.review(RealSheets.imported(Self.folder), existing: store.songs)
        XCTAssertEqual(review.newSongs.count, songCount - 1)
        XCTAssertEqual(review.alreadyCount, 1)
        XCTAssertEqual(review.songs.filter(\.alreadyInLibrary).map(\.song.id), ["ccli-7269101"])
        for song in review.newSongs { store.add(song) }
        XCTAssertEqual(store.songs.count, before + songCount)
        XCTAssertEqual(store.songs.filter { SongImport.ccliNumber(of: $0) == "7269101" }.count, 1, "no second Alleluia")
    }

    func testASongImportedThenRenamedBySyncIsInTheLibraryWhenImportedAgain() throws {
        _ = try worshipChordsFiles()
        let store = makeStore()
        let first = SongImport.review(RealSheets.imported(Self.folder), existing: store.songs)
        let alleluia = try XCTUnwrap(first.newSongs.first { $0.id == "ccli-7269101" })
        store.add(alleluia)
        let serverID = UUID()
        store.applySaved(syncedDTO(id: serverID, title: alleluia.title, ccli: "7269101"), replacing: alleluia.id)
        XCTAssertNil(store.songs.first { $0.id == "ccli-7269101" }, "the local id was renamed to the server's")
        let again = SongImport.review(RealSheets.imported(Self.folder), existing: store.songs)
        XCTAssertEqual(again.songs.first { $0.song.id == "ccli-7269101" }?.alreadyInLibrary, true)
        XCTAssertEqual(again.alreadyCount, 1)
    }

    func testAFileTheAppCannotReadFullyIsNamedAndNotSaved() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let noChords = dir.appendingPathComponent("words-only.cho")
        try "{title: Words only}\n{artist: Someone}\nJust words on a line\n".write(to: noChords, atomically: true, encoding: .utf8)
        let notAPDF = dir.appendingPathComponent("broken.pdf")
        try Data("not a pdf".utf8).write(to: notAPDF)
        let review = SongImport.review(SongImport.read([dir]), existing: [])
        XCTAssertTrue(review.songs.isEmpty)
        XCTAssertEqual(review.unreadable.map(\.fileName).sorted(), ["broken.pdf", "words-only.cho"])
        XCTAssertFalse(review.unreadable.allSatisfy { $0.problems.isEmpty }, "each names what stopped the reading")
    }

    func testImportedChordProFileKeepsTitleWritersCopyrightAndCCLINumber() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString).cho")
        let text = """
            {title: Morning Song}
            {artist: Jane Writer}
            {composer: Jane Writer}
            {lyricist: John Poet}
            {copyright: © 2024 Example Music}
            {ccli: 1234567}
            {key: G}
            {tempo: 96}
            {time: 3/4}

            {start_of_verse: Verse 1}
            [G]Morning [D]light on the [Em]hills
            {end_of_verse}
            """
        try text.write(to: file, atomically: true, encoding: .utf8)
        let candidate = SongImport.candidate(for: file)
        XCTAssertTrue(candidate.isComplete, candidate.problems.joined(separator: ", "))
        let song = try XCTUnwrap(candidate.song)
        XCTAssertEqual(song.id, "ccli-1234567")
        XCTAssertEqual(song.title, "Morning Song")
        XCTAssertEqual(song.key, "G")
        XCTAssertEqual(song.bpm, 96)
        XCTAssertEqual(song.time, "3/4")
        XCTAssertEqual(song.chart.meta["artist"], "Jane Writer")
        XCTAssertEqual(song.chart.meta["composer"], "Jane Writer")
        XCTAssertEqual(song.chart.meta["lyricist"], "John Poet")
        XCTAssertEqual(song.chart.meta["copyright"], "© 2024 Example Music")
        XCTAssertEqual(song.chart.meta["ccli"], "1234567")
        XCTAssertEqual(song.credits, ["Music: Jane Writer", "Words: John Poet", "© 2024 Example Music", "CCLI Song #1234567"])
        XCTAssertEqual(song.chart.sections.first?.chords, ["G", "D", "Em"])
    }

    // MARK: Other chord sheets (PLS-4 piece 5): "we should support different format of files that has chords and lyrics"

    private static let amazingGrace = """
        Amazing Grace
        John Newton
        Key: G
        Tempo: 72

        Verse 1
        G         G7        C      G
        Amazing grace, how sweet the sound
        Em       D
        That saved a wretch like me
        """

    private func write(_ name: String, _ text: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func assertAmazingGrace(_ candidate: ImportCandidate, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertTrue(candidate.isComplete, candidate.problems.joined(separator: ", "), file: file, line: line)
        let song = try XCTUnwrap(candidate.song, file: file, line: line)
        XCTAssertEqual(song.title, "Amazing Grace", file: file, line: line)
        XCTAssertEqual(song.key, "G", file: file, line: line)
        XCTAssertEqual(song.chart.sections.first?.chords, ["G", "G7", "C", "Em", "D"], file: file, line: line)
        XCTAssertTrue(song.chordPro.contains("Amazing") && song.chordPro.contains("wretch"), file: file, line: line)
    }

    func testOnSongAndPlainTextFilesWithChordsAboveTheWordsBecomeSongs() throws {
        try assertAmazingGrace(SongImport.candidate(for: write("grace.onsong", Self.amazingGrace)))
        try assertAmazingGrace(SongImport.candidate(for: write("grace.txt", Self.amazingGrace)))
        let song = try XCTUnwrap(SongImport.candidate(for: write("grace.onsong", Self.amazingGrace)).song)
        XCTAssertEqual(song.artist, "John Newton")
        XCTAssertEqual(song.bpm, 72)
    }

    func testPlainTextWhoseSecondLineIsALyricKeepsThatLyric() throws {
        let c = SongImport.candidate(for: try write("a.txt", "Title Here\nG      C\nLyric one\n"))
        XCTAssertEqual(c.song?.title, "Title Here")
        XCTAssertTrue(c.song?.chordPro.contains("Lyric") == true)
        XCTAssertTrue(c.song?.artist.isEmpty == true)
    }

    func testRTFAndWordFilesAreReadForTheirChordsAndWords() throws {
        let font = PlatformFontForTests.monospacedSystemFont(ofSize: 12, weight: .regular)
        let body = NSAttributedString(string: Self.amazingGrace, attributes: [.font: font])
        let all = NSRange(location: 0, length: body.length)
        let rtf = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString).rtf")
        try body.data(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]).write(to: rtf)
        try assertAmazingGrace(SongImport.candidate(for: rtf))
        // A small .docx written the way Word does: a deflated zip holding word/document.xml, one paragraph per line.
        let docx = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString).docx")
        try XCTUnwrap(
            Data(
                base64Encoded:
                    "UEsDBBQAAAAIADW6Yl3muHRrXAAAAGIAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbBXMTQqAIBBA4auE+xxr0SJKL9EFRKYfylGcIer22fLxwZvcE6/mxsJHoll12ihnp+XNyE0V4lntInkE4LBj9KxTRqqyphK91CwbZB9OvyH0xgwQEgmStPI/FNgPUEsDBBQAAAAIADW6Yl2on6WZFQEAAFUDAAARAAAAd29yZC9kb2N1bWVudC54bWydk0tPAyEUhf/KDWstbRfWTDrTGB+TaOKqusfhtkwcuIRLi/XXyzSduHFhYHF4ng+Sc1lvvuwARwzck6vFYjYXgK4j3bt9Ld62T9e3Ajgqp9VADmtxQhabZp0qTd3BoouQAY6rVAsTo6+k5M6gVTwjjy7v7ShYFfM07GWioH2gDpkz3w5yOZ/fSKt6J0bkB+nT2PtRwihnesVedflqH5AxHFE0d1Z9ZwC0IW+sZT7XjBrO6v+FeCbj4BVTJFcGeMFTBW2Zd4vWUwWrZZm9zPWeQ0ZYlJlbmFq7mkb3l4Uy4pThfszwCgwl4IQYIRoEpoPTZdxHe3neQ2E2RkVgdUQNClLA2BkY+k8E+1elyalq5e+PaH4AUEsBAhQDFAAAAAgANbpiXea4dGtcAAAAYgAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAACAA1umJdqJ+lmRUBAABVAwAAEQAAAAAAAAAAAAAAgAGNAAAAd29yZC9kb2N1bWVudC54bWxQSwUGAAAAAAIAAgCAAAAA0QEAAAAA"
            )
        ).write(to: docx)
        XCTAssertEqual(SongImport.kind(of: docx), .document)
        try assertAmazingGrace(SongImport.candidate(for: docx))
    }

    func testAnyPDFChordSheetWithSelectableTextBecomesASongAndAPictureOnlyOneIsNamed() throws {
        let font = PlatformFontForTests.monospacedSystemFont(ofSize: 12, weight: .regular)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let data = renderer.pdfData { context in
            context.beginPage()
            var y: CGFloat = 40
            for line in Self.amazingGrace.components(separatedBy: "\n") {
                (line as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: font])
                y += 16
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString).pdf")
        try data.write(to: url)
        try assertAmazingGrace(SongImport.candidate(for: url))

        let blank = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)-blank.pdf")
        try renderer.pdfData { $0.beginPage() }.write(to: blank)
        let c = SongImport.candidate(for: blank)
        XCTAssertNil(c.song)
        XCTAssertFalse(c.problems.isEmpty, "a PDF with no text is named, never saved")
    }

    // MARK: No CCLI number, copyright line or key; pictures ("we should be able to import without ccli, also ... picture with chords and lyrics")

    /// The files PLSB-12 found the importer rejecting. Skipped where the folder is absent.
    func testEverySheetInTheNotSongSelectFolderImportsWithoutCCLIOrCopyright() throws {
        let folder = RealSheets.notSongSelect
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path), !names.isEmpty else {
            throw XCTSkip("The Not SongSelect folder is not on this computer (\(folder.path))")
        }
        let files = names.filter { $0.lowercased().hasSuffix(".pdf") }.sorted()
        for name in files {
            let c = RealSheets.candidate(for: folder.appendingPathComponent(name))
            XCTAssertTrue(c.isComplete, "\(name): \(c.problems.joined(separator: ", "))")
            XCTAssertFalse(c.title?.hasPrefix("Page ") ?? false, "\(name): a viewer's page marker became the title")
        }
    }

    func testATextSheetWithNoTitleTakesItsTitleFromTheFileNameAndItsKeyFromItsFirstChord() throws {
        let text = "D         A\nWords go here and there\n"
        let c = SongImport.candidate(for: try write("My Untitled Song.txt", text))
        XCTAssertTrue(c.isComplete, c.problems.joined(separator: ", "))
        XCTAssertEqual(c.song?.title, "My Untitled Song")
        XCTAssertEqual(c.song?.key, "D")
    }

    func testASheetThatSaysItsKeyInWordsKeepsTheSharp() throws {
        let text = "Key - F#\n\nD         A\nWords go here and there\n"
        let c = SongImport.candidate(for: try write("Sharp Song.txt", text))
        XCTAssertEqual(c.key, "F#")
    }

    func testAPDFThatIsAPictureOfAChordSheetIsReadOffTheImage() throws {
        let font = PlatformFontForTests.monospacedSystemFont(ofSize: 40, weight: .regular)
        let bounds = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let image = UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            var y: CGFloat = 60
            for line in Self.amazingGrace.components(separatedBy: "\n") {
                (line as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                y += 60
            }
        }
        let pdf = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            image.draw(in: bounds)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)-picture.pdf")
        try pdf.write(to: url)
        XCTAssertEqual(PDFDocument(url: url)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), "", "the PDF has no text layer")
        let c = SongImport.candidate(for: url)
        XCTAssertTrue(c.isComplete, c.problems.joined(separator: ", "))
        XCTAssertEqual(c.song?.chart.sections.first?.chords.prefix(3), ["G", "G7", "C"], "the chords sit over their words in the picture")

        let png = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)-photo.png")
        try XCTUnwrap(image.pngData()).write(to: png)
        XCTAssertEqual(SongImport.kind(of: png), .picture)
        XCTAssertTrue(SongImport.candidate(for: png).isComplete)
    }

    func testMinorKeyAndBracketedChordsFollowTheKey() {
        XCTAssertEqual(SongImport.libraryKey("Ebm"), "E♭m", "a minor key is filed under that minor key")
        XCTAssertEqual(SongImport.libraryKey("Bb"), "B♭")
        let display = ChordDisplay(writtenKey: "D", key: "E")
        XCTAssertEqual(display.name(for: "(D/F#)"), "(E/G♯)", "an optional chord in brackets moves with the key")
        XCTAssertEqual(display.name(for: "(To Chorus)"), "(To Chorus)", "a direction stays as written")
    }
}

/// The counts a folder reading passes on, kept in the order they arrive from the readers' threads.
private final class Counts: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [(done: Int, total: Int)] = []
    func hear(_ done: Int, _ total: Int) { lock.withLock { kept.append((done, total)) } }
    var heard: [(done: Int, total: Int)] { lock.withLock { kept } }
}
