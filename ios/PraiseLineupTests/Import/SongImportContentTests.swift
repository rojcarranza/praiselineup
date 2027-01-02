// Add song reads a file by what is inside it, never by its name (PLS-1190, part read-by-content; spec proofs/tla/AddSongIntake.tla, rules 1, 3 and 8):
// the same sheet reads the same under any file name and in any folder, a file that is no chord sheet is named and never saved, a Word file over
// 25 MB is named without being opened, an RTF file with a picture stored as raw bytes keeps the words after it, one that was cut off is named and
// never holds up the rest, a folder's files are all counted, the Files picker offers every file, and the reading overlay tells a PDF, a picture or a
// folder from a text file by its first bytes. One sheet, Amazing Grace, is written as each kind of file (`Support/ImportSampleFiles.swift`); the
// readers of each kind keep their own tests in SongImportTests.

import Foundation
import Testing
import UniformTypeIdentifiers
import os

@testable import PraiseLineup

/// The kinds of file that hold a chord sheet, each as a program writes it.
private enum Sheet: String, CaseIterable, Sendable {
    case chordsAboveWords, chordProBrackets, bothMixed, word, rtf, textPDF, songSelectPDF, picturePDF, picture

    var data: Data {
        switch self {
        case .chordsAboveWords: Data(ImportSampleFiles.amazingGrace.utf8)
        case .chordProBrackets: Data(ImportSampleFiles.amazingGraceChordPro.utf8)
        case .bothMixed:
            Data(
                """
                Amazing Grace
                John Newton
                Key: G

                Verse 1
                [G]Amazing [G7]grace, how [C]sweet the [G]sound
                Em       D
                That saved a wretch like me
                """.utf8)
        case .word: ImportSampleFiles.docx
        case .rtf: ImportSampleFiles.rtf
        case .textPDF: ImportSampleFiles.textPDF
        case .songSelectPDF: ImportSampleFiles.songSelectPDF
        case .picturePDF: ImportSampleFiles.picturePDF
        case .picture: ImportSampleFiles.png
        }
    }

    /// What `SongImport.kind(of:)` makes of it.
    var kind: ImportFileKind {
        switch self {
        case .chordsAboveWords, .chordProBrackets, .bothMixed: .chordPro
        case .word, .rtf: .document
        case .textPDF, .songSelectPDF, .picturePDF: .songSelectPDF
        case .picture: .picture
        }
    }

    /// Pictures are read with Vision, which takes seconds a page, so they are tried under fewer names.
    var isPicture: Bool { self == .picturePDF || self == .picture }
}

/// What `SongImport.read` gives, or nil when it has not ended after two minutes: a reader that never comes back cannot be stopped, so it gets a
/// thread of its own, which is left behind.
private func readInTime(_ picked: [URL]) -> [ImportCandidate]? {
    let ended = DispatchSemaphore(value: 0)
    let read = OSAllocatedUnfairLock<[ImportCandidate]?>(initialState: nil)
    Thread.detachNewThread {
        let candidates = SongImport.read(picked)
        read.withLock { $0 = candidates }
        ended.signal()
    }
    return ended.wait(timeout: .now() + 120) == .success ? read.withLock { $0 } : nil
}

/// The lines the review shows, as the approved design draws them (design-system add-song card).
private enum NotSaved {
    static let noChords = "Not saved: no chords found in this file"
    static let unreadable = "Not saved: this file could not be read"
}

/// Names a person or another app gives a file; the wrong ones (a text file called .pdf, a PDF called .txt) are the sharpest.
private let names = ["grace", "grace.md", "grace.csv", "grace.txt", "grace.pdf", "grace.png", "grace.docx", "grace.rtf", "grace.pro", "grace.cho"]
private let pictureNames = ["grace", "grace.md", "grace.txt", "grace.pdf"]

/// The same numbers for the same seed on every run (SplitMix64), so a failing file can be made again.
private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A song of three verses with other chords in each, so a picture between two of them shows which part was lost.
private enum RawPictureSong {
    static let verses = [
        """
        Amazing Grace
        Key: G

        Verse 1
        G         C      G
        Amazing grace, how sweet the sound
        """,
        """

        Verse 2
        Em       D
        That saved a wretch like me
        """,
        """

        Verse 3
        Am            D7
        Through many dangers, toils and snares
        """,
    ]

    static var icon: Data {
        get throws {
            let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            return try Data(contentsOf: ios.appendingPathComponent("PraiseLineup/Assets.xcassets/AppIcon.appiconset/AppIcon-Tinted.png"))
        }
    }

    static func expectWhole(_ c: ImportCandidate, _ label: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(c.problems == [], "\(label)", sourceLocation: sourceLocation)
        #expect(c.song?.title == "Amazing Grace", "\(label)", sourceLocation: sourceLocation)
        #expect(c.song?.chart.sections.map(\.chords) == [["G", "C"], ["Em", "D"], ["Am", "D7"]], "\(label)", sourceLocation: sourceLocation)
        #expect(
            c.song?.chart.sections.flatMap(\.lines).map(\.lyrics) == [
                "Amazing grace, how sweet the sound", "That saved a wretch like me", "Through many dangers, toils and snares",
            ], "\(label)", sourceLocation: sourceLocation)
    }
}

private struct NotSheet: Sendable {
    let label: String
    let data: Data
    let line: String

    static var all: [NotSheet] {
        [
            NotSheet(label: "words only", data: Data(ImportSampleFiles.wordsOnly.utf8), line: NotSaved.noChords),
            NotSheet(label: "empty", data: Data(), line: NotSaved.unreadable),
            NotSheet(
                label: "recording", data: Data([0x49, 0x44, 0x33, 0x04, 0x00, 0x1F, 0x76, 0xFF, 0xFB] + Array(repeating: 0, count: 64)),
                line: NotSaved.unreadable),
            NotSheet(label: "damaged PDF", data: Data("%PDF-1.4\n1 0 obj << /Broken".utf8), line: NotSaved.unreadable),
            NotSheet(label: "damaged picture", data: Data(ImportSampleFiles.png.prefix(40)), line: NotSaved.unreadable),
            NotSheet(
                label: "zip that is no Word file", data: Data([0x50, 0x4B, 0x03, 0x04] + Array(repeating: 7, count: 40)), line: NotSaved.unreadable),
        ]
    }
}

/// Intent (PLS-1190's approved plan, part read-by-content): "Make Add song read every file by its content, never by its file name. Today a
/// chord sheet named .md or .csv is refused although the Files picker offers it, and folder files with unknown endings are left out with
/// nothing said." Model rule 1: the same thing is read the same way whatever its file is called. Rule 3: nothing brought is lost without
/// a word. Rule 8: only a chord sheet becomes a song; an empty, damaged or unrelated file is never saved.
@Suite(.serialized) struct SongImportContentTests {
    // MARK: Rule 1: the same sheet reads the same under any file name

    @Test(arguments: Sheet.allCases)
    fileprivate func theSameChordSheetReadsTheSameUnderAnyFileName(_ sheet: Sheet) throws {
        let scratch = try Scratch()
        for name in sheet.isPicture ? pictureNames : names {
            let c = SongImport.candidate(for: try scratch.write(sheet.data, named: name))
            #expect(c.isComplete, "\(sheet) named \(name): \(c.problems.joined(separator: ", "))")
            #expect(c.song?.chart.sections.first?.chords.prefix(3) == ["G", "G7", "C"], "\(sheet) named \(name)")
            if !sheet.isPicture {
                #expect(c.song?.title == "Amazing Grace", "\(sheet) named \(name)")
                #expect(c.song?.chart.chords == ImportSampleFiles.chords, "\(sheet) named \(name)")
                #expect(c.song?.id == "cho-amazinggrace", "\(sheet) named \(name)")
            }
        }
    }

    @Test(arguments: Sheet.allCases)
    fileprivate func aFileIsToldByItsFirstBytesAndNotByItsName(_ sheet: Sheet) throws {
        let scratch = try Scratch()
        for name in ["grace", "grace.md", "grace.pdf", "grace.png", "grace.txt"] {
            #expect(SongImport.kind(of: try scratch.write(sheet.data, named: name)) == sheet.kind, "\(sheet) named \(name)")
        }
    }

    /// The plan's table has a SongSelect PDF kind; its sample must be one by the reader's own test (a key line and a CCLI footer), so the
    /// cases above that run it under every name, by its first bytes and in a picked folder cover that kind and not only a plain text PDF.
    @Test
    func theSongSelectSampleHasTheLayoutTheAppCountsAsSongSelects() throws {
        let scratch = try Scratch()
        #expect(SongSelectPDF.read(url: try scratch.write(Sheet.songSelectPDF.data, named: "grace.pdf")).isSongSelectLayout)
        #expect(!SongSelectPDF.read(url: try scratch.write(Sheet.textPDF.data, named: "grace.pdf")).isSongSelectLayout)
    }

    @Test
    func textInAnotherEncodingIsStillText() throws {
        let scratch = try Scratch()
        let sheet = ImportSampleFiles.amazingGrace
        let utf16 = try #require(sheet.data(using: .utf16))
        let latin = try #require("\(sheet)\nCafé".data(using: .windowsCP1252))
        for (label, data) in [("UTF-16 with a mark", utf16), ("Windows-1252", latin)] {
            let c = SongImport.candidate(for: try scratch.write(data, named: "grace.md"))
            #expect(c.isComplete, "\(label): \(c.problems.joined(separator: ", "))")
            #expect(c.song?.chart.chords == ImportSampleFiles.chords, "\(label)")
        }
    }

    @Test
    func anRTFDPackageIsOneFileWhetherPickedAloneOrInAFolder() throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("rtfd")
        let package = folder.appendingPathComponent("grace.rtfd")
        try ImportSampleFiles.rtfd.write(to: package, options: .atomic, originalContentsURL: nil)
        #expect(SongImport.kind(of: package) == .document)
        for picked in [package, folder] {
            let candidates = SongImport.read([picked])
            #expect(candidates.map(\.fileName) == ["grace.rtfd"], "\(picked.lastPathComponent) is one file, not a folder of its inside")
            #expect(candidates.first?.song?.chart.chords == ImportSampleFiles.chords)
        }
    }

    // MARK: Rule 8: only a chord sheet becomes a song

    @Test(arguments: NotSheet.all)
    fileprivate func aFileThatIsNoChordSheetIsNamedAndNeverSavedUnderAnyName(_ item: NotSheet) throws {
        let scratch = try Scratch()
        for name in ["notes", "notes.txt", "notes.md", "notes.pdf", "notes.png", "notes.docx"] {
            let c = SongImport.candidate(for: try scratch.write(item.data, named: name))
            #expect(c.song == nil, "\(item.label) named \(name) was saved")
            #expect(c.problems == [item.line], "\(item.label) named \(name)")
        }
    }

    /// A zip is opened as a Word file only up to a size: a backup or stems folder picked with the sheets must not be loaded whole.
    /// The large file is a real Word file, so without the limit it would read as a song.
    @Test
    func aWordFileOverTheSizeLimitIsNamedWithoutBeingOpened() throws {
        let scratch = try Scratch()
        let small = try scratch.write(ImportSampleFiles.docx(paddedBy: 1_000), named: "grace.docx")
        #expect(SongImport.kind(of: small) == .document, "the padded file reads as Word when it is small")
        let large = try scratch.write(ImportSampleFiles.docx(paddedBy: 26_000_000), named: "grace.docx")
        #expect(SongImport.kind(of: large) == .unknown)
        let candidate = SongImport.candidate(for: large)
        #expect(candidate.song == nil)
        #expect(candidate.problems == [NotSaved.unreadable])
    }

    // MARK: R14: a file read in part is never saved

    /// Intent (PRD section 6.6, rule 26): "A file the app could not read fully is never saved with chords missing." A PDF with the sheet as text on
    /// one page and as a picture on another was read off its text alone and saved without the picture page's chords.
    @Test(arguments: [
        ([true, false], "Page 2 could not be read fully"), ([false, true], "Page 1 could not be read fully"),
        ([true, false, false], "Pages 2, 3 could not be read fully"),
    ])
    func aPDFWithTextPagesAndPicturePagesIsNamedAndNotSaved(_ isText: [Bool], _ line: String) throws {
        let scratch = try Scratch()
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.pdf(pagesAsText: isText), named: "grace.pdf"))
        #expect(c.song == nil)
        #expect(c.problems == [line])
        #expect(SongImport.review([c], existing: []).unreadable.map(\.fileName) == ["grace.pdf"])
    }

    /// The same intent: a real sheet prints its footer on both pages, and was saved without the bridge on its second page, since the first
    /// footer was taken for the song's end.
    @Test(arguments: [
        ("CCLI Song # 1234567", "Amazing Grace\nJohn Newton"),
        (
            "“Amazing Grace” | Words and music by John Newton\n© 1779 Public Domain\nAll Rights Reserved. Used By Permission.",
            "AMAZING GRACE   John Newton"
        ),
    ])
    func aSongWithItsFooterOnEveryPageIsReadToItsEnd(_ footer: String, _ title: String) throws {
        let scratch = try Scratch()
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.pdfWithAFooterOnEveryPage(footer, title: title), named: "grace.pdf"))
        #expect(c.problems == [])
        #expect(c.song?.chart.chords == ImportSampleFiles.chords + ImportSampleFiles.secondVerseChords)
    }

    /// Intent: the review of this reader: an empty tempo took the time signature's first number, "Time: 4", as the song's tempo line.
    @Test(arguments: [("Time: 4/4", nil), ("· Time: 4/4", nil), ("ca. 80", "ca. 80"), ("68.5", "68.5")])
    func aPDFsTempoLineIsKeptAsPrintedAndAnEmptyOneIsNone(_ printed: String, _ tempo: String?) throws {
        let scratch = try Scratch()
        let sheet = ImportSampleFiles.amazingGrace.replacingOccurrences(of: "Tempo: 72", with: "Tempo: \(printed)")
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.pdf(pages: [sheet]), named: "grace.pdf"))
        #expect(c.problems == [])
        #expect(c.song.map { $0.chart.meta["tempo"] } == tempo)
    }

    /// Intent: the same review: a sheet that prints its composer's line again on its next page had it among the song's words.
    @Test func aNamedLineRepeatedOnTheNextPageIsNoneOfTheWords() throws {
        let scratch = try Scratch()
        let first = ImportSampleFiles.amazingGrace.replacingOccurrences(of: "John Newton", with: "Composer: John Newton")
        let pages = [first, "Composer: John Newton\n" + ImportSampleFiles.secondVerse]
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.pdf(pages: pages), named: "grace.pdf"))
        let chart = try #require(c.song).chart
        #expect(chart.meta["composer"] == "John Newton")
        #expect(chart.chords == ImportSampleFiles.chords + ImportSampleFiles.secondVerseChords)
        #expect(!chart.sections.contains { $0.lines.contains { $0.lyrics.contains("Composer") } })
    }

    /// Intent: a second line under the title that no name explains, a subtitle or more writers, was left out of the saved song with no word about it,
    /// and stood among the words when the next page printed it again. The sheet does not say which it is, so the song keeps it as its subtitle.
    @Test(arguments: [
        ("John Newton\nEvening hymn", "Evening hymn"),
        ("John Newton\nAnna Visser | Sam Mulder\n(based on the recording by Ruth)", "Anna Visser | Sam Mulder | (based on the recording by Ruth)"),
        ("(based on the recording by Ruth)\nJohn Newton", "(based on the recording by Ruth)"),
        ("John Newton\nArranged by Ruth\nSubtitle: Evening hymn", "Evening hymn | Arranged by Ruth"),
    ])
    func aPDFsUnnamedLineUnderTheTitleIsKeptAsTheSubtitle(_ underTitle: String, _ subtitle: String) throws {
        let scratch = try Scratch()
        let first = ImportSampleFiles.amazingGrace.replacingOccurrences(of: "John Newton", with: underTitle)
        let pages = [first, "Amazing Grace\n\(underTitle)\n\(ImportSampleFiles.secondVerse)"]
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.pdf(pages: pages), named: "grace.pdf"))
        #expect(c.problems == [])
        let chart = try #require(c.song).chart
        #expect(chart.meta["artist"] == "John Newton")
        #expect(chart.meta["subtitle"] == subtitle)
        #expect(chart.chords == ImportSampleFiles.chords + ImportSampleFiles.secondVerseChords)
        let words = chart.sections.flatMap { $0.lines.map(\.lyrics) }
        #expect(!words.contains { underTitle.components(separatedBy: "\n").contains($0) }, "\(words)")
    }

    /// A picture between the words of a document can hold the rest of the song, and one with no chords, such as a church's name, changes nothing.
    @Test(arguments: [(ImportSampleFiles.amazingGrace, false), (ImportSampleFiles.lastWords, true)])
    func aWordFileIsSavedOnlyWhenItsPicturesHoldNoChords(_ inPicture: String, _ isSaved: Bool) throws {
        let scratch = try Scratch()
        let picture = ImportSampleFiles.picture(of: inPicture).pngData()!
        let c = SongImport.candidate(
            for: try scratch.write(ImportSampleFiles.docx(with: picture, named: "word/media/image1.png"), named: "grace.docx"))
        #expect((c.song != nil) == isSaved)
        #expect(c.problems == (isSaved ? [] : ["A picture in it could not be read"]))
    }

    /// Two pages taken with the camera, the second out of focus. The reader finds some of the chords of the first blur, which were saved without
    /// the rest, and nothing at the second, which is not the same as an empty page.
    @Test(arguments: [14.0, 28.0])
    func aScanWithAPageOutOfFocusIsNamedAndNotSaved(_ blur: Double) throws {
        let pages = [ImportSampleFiles.image, ImportSampleFiles.image(blurredBy: blur)].map { $0.cgImage! }
        let c = SongImport.candidate(scan: pages, name: "Scanned sheet")
        #expect(c.song == nil)
        #expect(c.problems == ["Page 2 could not be read fully"])
    }

    /// The text reader can fail on a page, as it does when it is stopped: that was taken for a page with nothing on it, whose chords were then
    /// missing from the saved song. `readLines` gives no lines at all after such a failure, and its page counts as unread.
    @Test
    func aPictureTheTextReaderFailsOnIsNotTakenForAnEmptyOne() async throws {
        let picture = try #require(ImportSampleFiles.image.cgImage)
        let reading = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await PictureSheet.recognise([picture])
        }
        await #expect(throws: (any Error).self) { try await reading.value }
    }

    /// The other side: a page with nothing the reader left out does not hold the song back, whatever its box or turn.
    @Test(arguments: ImportSampleFiles.SecondPage.allCases)
    func aPageWithNoChordsToReadDoesNotKeepASheetFromBeingSaved(_ second: ImportSampleFiles.SecondPage) throws {
        let scratch = try Scratch()
        let c = SongImport.candidate(for: try scratch.write(ImportSampleFiles.textPDF(then: second), named: "grace.pdf"))
        #expect(c.isComplete, "\(second): \(c.problems.joined(separator: ", "))")
        #expect(c.song?.chart.chords == ImportSampleFiles.chords, "\(second)")
    }

    // MARK: An RTF file with a picture stored as raw bytes

    /// Intent (issue #1555): "Importing an RTF file whose picture is stored as raw bytes gives every chord and word after the picture, or names the
    /// file as not read." The app's own icon is a PNG with more `}` than `{` among its bytes, which ended the text at the picture.
    @Test(arguments: [false, true])
    func anRTFFileWithARawPictureIsReadPastIt(_ isPackage: Bool) throws {
        let scratch = try Scratch()
        let picture = try RawPictureSong.icon
        #expect(picture.filter { $0 == UInt8(ascii: "}") }.count > picture.filter { $0 == UInt8(ascii: "{") }.count)
        let file = ImportSampleFiles.rtf([.text(RawPictureSong.verses[0]), .rawPicture(picture), .text(RawPictureSong.verses[1...].joined(separator: "\n"))])
        let c = SongImport.candidate(
            for: isPackage
                ? try scratch.write(file, named: "TXT.rtf", in: try scratch.folder("grace.rtfd")).deletingLastPathComponent()
                : try scratch.write(file, named: "grace.rtf"))
        RawPictureSong.expectWhole(c, "package: \(isPackage)")
    }

    /// The same intent for any picture: its bytes are often the braces, backslashes and control words that RTF itself is written with.
    @Test
    func wordsAfterARawPictureAreReadWhateverItsBytes() throws {
        let scratch = try Scratch()
        var random = SeededRandom(state: 1555)
        let signs = [#"{"#, #"}"#, #"\"#, #"\bin9 "#, #"\par "#, "\n", " "].map { Array($0.utf8) }
        for number in 0..<200 {
            // Which of the three verses have a picture before them, at least one.
            let places = Int.random(in: 1...7, using: &random)
            var pieces: [ImportSampleFiles.RTFPiece] = []
            for (index, verse) in RawPictureSong.verses.enumerated() {
                if places & (1 << index) != 0 {
                    var picture: [UInt8] = []
                    for _ in 0..<Int.random(in: 1...300, using: &random) {
                        picture += Bool.random(using: &random) ? signs.randomElement(using: &random)! : [UInt8.random(in: 0...255, using: &random)]
                    }
                    pieces.append(.rawPicture(Data(picture), kind: "wmetafile8"))
                }
                pieces.append(.text(verse))
            }
            RawPictureSong.expectWhole(
                SongImport.candidate(for: try scratch.write(ImportSampleFiles.rtf(pieces), named: "grace.rtf")), "file \(number), pictures \(places)")
        }
    }

    /// The other half of the intent: where the picture ends cannot be told, so the file is named instead of offered with its first verse alone.
    @Test
    func anRTFFileWhoseRawPictureHasNoKnownEndIsNamedAndNotSaved() throws {
        let scratch = try Scratch()
        let picture = try RawPictureSong.icon
        func file(count: String) -> Data {
            ImportSampleFiles.rtf([
                .text(RawPictureSong.verses[0]), .rawPicture(picture, count: count), .text(RawPictureSong.verses[1...].joined(separator: "\n")),
            ])
        }
        let size = picture.count
        var damaged = ["1", "\(size - 1)", "\(size + 1)", "\(size * 10)", "99999999999999999999"].map { ("\(size) bytes said to be \($0)", file(count: $0)) }
        let whole = file(count: "\(size)")
        let start = try #require(whole.range(of: Data(#"\bin"#.utf8))).lowerBound
        damaged += [4, 6, 10, 11, 12, 5_000, 10 + size].map { ("cut \($0) bytes after the control word's start", whole.prefix(start + $0)) }
        for (label, data) in damaged {
            let c = SongImport.candidate(for: try scratch.write(data, named: "grace.rtf"))
            #expect(c.song == nil, "\(label)")
            #expect(c.problems == [NotSaved.unreadable], "\(label)")
        }
    }

    // MARK: An RTF file that was cut off

    /// Intent (issue #1546): "Importing an RTF file that was cut off partway ends with the file named as not readable, and the other files in
    /// the same import are still offered." The system's reader never came back from one that ends inside its table of colors. Every cut of the
    /// file is tried, from the first that still reads as RTF, beside one whole sheet, as a half-finished download leaves them in a folder.
    @Test(arguments: [false, true])
    func anRTFFileCutOffAnywhereIsNamedAndTheOtherFilesAreStillOffered(_ isPackage: Bool) throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("Sunday")
        let whole = isPackage ? try #require(ImportSampleFiles.rtfd.fileWrappers?["TXT.rtf"]?.regularFileContents) : ImportSampleFiles.rtf
        #expect(whole.range(of: Data("expandedcolortbl".utf8)) != nil, "the sample has the table whose cut the reader never came back from")
        let cuts = Array(#"{\rtf"#.count..<whole.count)
        for cut in cuts {
            if isPackage {
                try scratch.write(whole.prefix(cut), named: "TXT.rtf", in: folder.appendingPathComponent("cut-\(cut).rtfd"))
            } else {
                try scratch.write(whole.prefix(cut), named: "cut-\(cut).rtf", in: folder)
            }
        }
        try scratch.write(Sheet.rtf.data, named: "whole.rtf", in: folder)

        let candidates = try #require(readInTime([folder]), "the import did not end")
        let review = SongImport.review(candidates, existing: [])
        #expect(review.songs.map(\.song.title) == ["Amazing Grace"])
        #expect(review.songs.first?.files == ["whole.rtf"])
        #expect(review.unreadable.count == cuts.count)
        #expect(review.unreadable.allSatisfy { $0.problems == [NotSaved.unreadable] })
    }

    /// The same fault in a file that is not cut off: with the last color's `;` damaged, the reader never came back either.
    @Test
    func anRTFFileWhoseTableOfColorsIsDamagedIsReadForItsChords() throws {
        let scratch = try Scratch()
        var damaged = ImportSampleFiles.rtf
        let table = try #require(damaged.range(of: Data("expandedcolortbl".utf8)))
        let end = try #require(damaged.range(of: Data(";}".utf8), in: table.upperBound..<damaged.endIndex))
        damaged[end.lowerBound] = UInt8(ascii: ":")
        let candidates = try #require(readInTime([try scratch.write(damaged, named: "grace.rtf")]), "the import did not end")
        #expect(candidates.first?.song?.chart.chords == ImportSampleFiles.chords)
    }

    // MARK: Rule 3: nothing brought is lost without a word

    @Test
    func everyFileOfAPickedFolderIsCountedAndTheOnesThatAreNoChordSheetsAreNamed() throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("Sunday")
        // Chord sheets under names the app never knew, and files that are none.
        let sheets: [(String, Data)] = [
            ("grace.md", Sheet.chordsAboveWords.data), ("grace", Sheet.chordProBrackets.data), ("grace.csv", Sheet.rtf.data),
            ("grace.bin", Sheet.word.data), ("grace.dat", Sheet.textPDF.data), ("grace.txt", Sheet.songSelectPDF.data),
        ]
        for (name, data) in sheets { try scratch.write(data, named: name, in: folder) }
        let others = NotSheet.all
        for (index, item) in others.enumerated() { try scratch.write(item.data, named: "other-\(index).xyz", in: folder) }
        _ = try scratch.folder("Sunday/Archive")
        try scratch.write(Data("hidden".utf8), named: ".DS_Store", in: folder)

        let candidates = SongImport.read([folder])
        #expect(candidates.count == sheets.count + others.count + 1, "every visible entry of the folder is a candidate")
        let review = SongImport.review(candidates, existing: [])
        #expect(review.fileCount == candidates.count)
        #expect(review.songs.count == 1, "six files of one song are one song")
        #expect(review.songs.first?.files.count == sheets.count)
        #expect(
            review.unreadable.map(\.fileName).sorted() == (others.indices.map { "other-\($0).xyz" } + ["Archive"]).sorted(),
            "each file that is no chord sheet is named in the review")
        #expect(review.unreadable.allSatisfy { !$0.problems.isEmpty }, "each names why it is not saved")
        #expect(review.summary.contains("\(review.unreadable.count) files could not be read fully"), "\(review.summary)")
    }

    @Test
    func filesAndFoldersPickedTogetherAreAllCounted() throws {
        let scratch = try Scratch()
        let folder = try scratch.folder("Folder")
        try scratch.write(Sheet.chordsAboveWords.data, named: "a.md", in: folder)
        try scratch.write(Data(), named: "empty", in: folder)
        let alone = try scratch.write(Sheet.rtf.data, named: "b.csv")
        let candidates = SongImport.read([alone, folder])
        #expect(candidates.map(\.fileName) == ["b.csv", "a.md", "empty"])
        #expect(candidates.filter { $0.song != nil }.count == 2)
    }

    // MARK: The Files picker and the reading overlay

    @Test(arguments: ["md", "csv", "webp", "gif", "pro", "xyz", "pdf", "rtfd"])
    func theFilesPickerOffersEveryFile(_ ext: String) {
        let type = UTType(filenameExtension: ext) ?? .data
        #expect(SongImport.contentTypes.contains { type.conforms(to: $0) }, ".\(ext) is offered")
    }

    @Test
    func theFilesPickerOffersFoldersAndFilesWithNoEnding() {
        #expect(SongImport.contentTypes.contains { UTType.folder.conforms(to: $0) }, "a folder is offered")
        #expect(SongImport.contentTypes.contains { UTType.data.conforms(to: $0) }, "a file with no ending is offered")
    }

    /// The overlay says pictures take longer when the pick may hold one; a file's name does not tell, so its first bytes do.
    @Test
    func theOverlayCountsAPDFAPictureOrAFolderAsPicturesWhateverTheyAreCalled() throws {
        let scratch = try Scratch()
        #expect(SongImport.mayHoldPictures([try scratch.write(Sheet.textPDF.data, named: "sheet.txt")]))
        #expect(SongImport.mayHoldPictures([try scratch.write(Sheet.picture.data, named: "photo.md")]))
        #expect(SongImport.mayHoldPictures([try scratch.folder("Songs")]))
        #expect(!SongImport.mayHoldPictures([try scratch.write(Sheet.chordsAboveWords.data, named: "sheet.pdf")]))
    }
}
