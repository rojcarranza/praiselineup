// Add song reads a file by what is inside it, never by its name (PLS-1190, part read-by-content; model AddSongIntake.tla, rules 1, 3 and 8):
// the same sheet reads the same under any file name and in any folder, a file that is no chord sheet is named and never saved, a folder's
// files are all counted, and the Files picker offers every file. One sheet, Amazing Grace, is written as each kind of file
// (`Support/ImportSampleFiles.swift`); the readers of each kind keep their own tests in SongImportTests.

import UniformTypeIdentifiers
import XCTest

@testable import PraiseLineup

/// Intent (PLS-1190's approved plan, part read-by-content): "Make Add song read every file by its content, never by its file name. Today a
/// chord sheet named .md or .csv is refused although the Files picker offers it, and folder files with unknown endings are left out with
/// nothing said." Model rule 1: the same thing is read the same way whatever its file is called. Rule 3: nothing brought is lost without
/// a word. Rule 8: only a chord sheet becomes a song; an empty, damaged or unrelated file is never saved.
@MainActor
final class SongImportContentTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pl-content-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// The kinds of file that hold a chord sheet, each as a program writes it.
    private enum Sheet: String, CaseIterable {
        case chordsAboveWords, chordProBrackets, bothMixed, word, rtf, textPDF, picturePDF, picture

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
            case .picturePDF: ImportSampleFiles.picturePDF
            case .picture: ImportSampleFiles.png
            }
        }

        /// Pictures are read with Vision, which takes seconds a page, so they are tried under fewer names.
        var isPicture: Bool { self == .picturePDF || self == .picture }
    }

    /// Names a person or another app gives a file; the wrong ones (a text file called .pdf, a PDF called .txt) are the sharpest.
    private static let names = ["grace", "grace.md", "grace.csv", "grace.txt", "grace.pdf", "grace.png", "grace.docx", "grace.rtf", "grace.pro", "grace.cho"]
    private static let pictureNames = ["grace", "grace.md", "grace.txt", "grace.pdf"]

    private func write(_ data: Data, named name: String, in folder: URL? = nil) throws -> URL {
        let dir = folder ?? root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private static let notSaved = (
        noChords: "Not saved: no chords found in this file", unreadable: "Not saved: this file could not be read"
    )

    // MARK: Rule 1: the same sheet reads the same under any file name

    func testTheSameChordSheetReadsTheSameUnderAnyFileName() throws {
        for sheet in Sheet.allCases {
            for name in sheet.isPicture ? Self.pictureNames : Self.names {
                let url = try write(sheet.data, named: name)
                let c = SongImport.candidate(for: url)
                XCTAssertTrue(c.isComplete, "\(sheet) named \(name): \(c.problems.joined(separator: ", "))")
                XCTAssertEqual(c.song?.chart.sections.first?.chords.prefix(3), ["G", "G7", "C"], "\(sheet) named \(name)")
                if !sheet.isPicture {
                    XCTAssertEqual(c.song?.title, "Amazing Grace", "\(sheet) named \(name)")
                    XCTAssertEqual(c.song?.chart.chords, ImportSampleFiles.chords, "\(sheet) named \(name)")
                    XCTAssertEqual(c.song?.id, "cho-amazinggrace", "\(sheet) named \(name)")
                }
            }
        }
    }

    func testAFileIsToldByItsFirstBytesAndNotByItsName() throws {
        let cases: [(Sheet, ImportFileKind)] = [
            (.chordsAboveWords, .chordPro), (.chordProBrackets, .chordPro), (.bothMixed, .chordPro), (.word, .document), (.rtf, .document),
            (.textPDF, .songSelectPDF), (.picturePDF, .songSelectPDF), (.picture, .picture),
        ]
        for (sheet, kind) in cases {
            for name in ["grace", "grace.md", "grace.pdf", "grace.png", "grace.txt"] {
                XCTAssertEqual(SongImport.kind(of: try write(sheet.data, named: name)), kind, "\(sheet) named \(name)")
            }
        }
    }

    func testTextInAnotherEncodingIsStillText() throws {
        let sheet = ImportSampleFiles.amazingGrace
        let utf16 = try XCTUnwrap(sheet.data(using: .utf16))
        let latin = try XCTUnwrap("\(sheet)\nCafé".data(using: .windowsCP1252))
        for (label, data) in [("UTF-16 with a mark", utf16), ("Windows-1252", latin)] {
            let c = SongImport.candidate(for: try write(data, named: "grace.md"))
            XCTAssertTrue(c.isComplete, "\(label): \(c.problems.joined(separator: ", "))")
            XCTAssertEqual(c.song?.chart.chords, ImportSampleFiles.chords, label)
        }
    }

    func testAnRTFDPackageIsOneFileWhetherPickedAloneOrInAFolder() throws {
        let folder = root.appendingPathComponent("rtfd", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let package = folder.appendingPathComponent("grace.rtfd")
        try ImportSampleFiles.rtfd.write(to: package, options: .atomic, originalContentsURL: nil)
        XCTAssertEqual(SongImport.kind(of: package), .document)
        for picked in [package, folder] {
            let candidates = SongImport.read([picked])
            XCTAssertEqual(candidates.map(\.fileName), ["grace.rtfd"], "\(picked.lastPathComponent) is one file, not a folder of its inside")
            XCTAssertEqual(candidates.first?.song?.chart.chords, ImportSampleFiles.chords)
        }
    }

    // MARK: Rule 8: only a chord sheet becomes a song

    private func notSheets() throws -> [(label: String, data: Data, line: String)] {
        let truncatedPNG = ImportSampleFiles.png.prefix(40)
        return [
            ("words only", Data(ImportSampleFiles.wordsOnly.utf8), Self.notSaved.noChords),
            ("empty", Data(), Self.notSaved.unreadable),
            ("recording", Data([0x49, 0x44, 0x33, 0x04, 0x00, 0x1F, 0x76, 0xFF, 0xFB] + Array(repeating: 0, count: 64)), Self.notSaved.unreadable),
            ("damaged PDF", Data("%PDF-1.4\n1 0 obj << /Broken".utf8), Self.notSaved.unreadable),
            ("damaged picture", Data(truncatedPNG), Self.notSaved.unreadable),
            ("zip that is no Word file", Data([0x50, 0x4B, 0x03, 0x04] + Array(repeating: 7, count: 40)), Self.notSaved.unreadable),
        ]
    }

    func testAFileThatIsNoChordSheetIsNamedAndNeverSavedUnderAnyName() throws {
        for item in try notSheets() {
            for name in ["notes", "notes.txt", "notes.md", "notes.pdf", "notes.png", "notes.docx"] {
                let c = SongImport.candidate(for: try write(item.data, named: name))
                XCTAssertNil(c.song, "\(item.label) named \(name) was saved")
                XCTAssertEqual(c.problems, [item.line], "\(item.label) named \(name)")
            }
        }
    }

    // MARK: Rule 3: nothing brought is lost without a word

    func testEveryFileOfAPickedFolderIsCountedAndTheOnesThatAreNoChordSheetsAreNamed() throws {
        let folder = root.appendingPathComponent("Sunday", isDirectory: true)
        // Chord sheets under names the app never knew, and files that are none.
        let sheets: [(String, Data)] = [
            ("grace.md", Sheet.chordsAboveWords.data), ("grace", Sheet.chordProBrackets.data), ("grace.csv", Sheet.rtf.data),
            ("grace.bin", Sheet.word.data), ("grace.dat", Sheet.textPDF.data),
        ]
        for (name, data) in sheets { _ = try write(data, named: name, in: folder) }
        let others = try notSheets()
        for (index, item) in others.enumerated() { _ = try write(item.data, named: "other-\(index).xyz", in: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Archive"), withIntermediateDirectories: true)
        _ = try write(Data("hidden".utf8), named: ".DS_Store", in: folder)

        let candidates = SongImport.read([folder])
        XCTAssertEqual(candidates.count, sheets.count + others.count + 1, "every visible entry of the folder is a candidate")
        let review = SongImport.review(candidates, existing: [])
        XCTAssertEqual(review.fileCount, candidates.count)
        XCTAssertEqual(review.songs.count, 1, "five files of one song are one song")
        XCTAssertEqual(review.songs.first?.files.count, sheets.count)
        XCTAssertEqual(
            review.unreadable.map(\.fileName).sorted(), (others.indices.map { "other-\($0).xyz" } + ["Archive"]).sorted(),
            "each file that is no chord sheet is named in the review")
        XCTAssertTrue(review.unreadable.allSatisfy { !$0.problems.isEmpty }, "each names why it is not saved")
        XCTAssertTrue(review.summary.contains("\(review.unreadable.count) files could not be read fully"), review.summary)
    }

    func testFilesAndFoldersPickedTogetherAreAllCounted() throws {
        let folder = root.appendingPathComponent("Folder", isDirectory: true)
        _ = try write(Sheet.chordsAboveWords.data, named: "a.md", in: folder)
        _ = try write(Data(), named: "empty", in: folder)
        let alone = try write(Sheet.rtf.data, named: "b.csv")
        let candidates = SongImport.read([alone, folder])
        XCTAssertEqual(candidates.map(\.fileName), ["b.csv", "a.md", "empty"])
        XCTAssertEqual(candidates.filter { $0.song != nil }.count, 2)
    }

    // MARK: The Files picker

    func testTheFilesPickerOffersEveryFileAndFolder() {
        let offered = SongImport.contentTypes
        for ext in ["md", "csv", "webp", "gif", "pro", "xyz", "pdf", "rtfd"] {
            let type = UTType(filenameExtension: ext) ?? .data
            XCTAssertTrue(offered.contains { type.conforms(to: $0) }, ".\(ext) is offered")
        }
        XCTAssertTrue(offered.contains { UTType.folder.conforms(to: $0) }, "a folder is offered")
        XCTAssertTrue(offered.contains { UTType.data.conforms(to: $0) }, "a file with no ending is offered")
    }
}
