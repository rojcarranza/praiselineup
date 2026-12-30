// a Word, RTF or RTFD file whose picture is a Windows vector drawing (EMF, EMF+ or WMF): with chords in it the file is named and not saved,
// without any it is saved; a drawing cut short

import Foundation
import Testing
import UIKit

@testable import PraiseLineup

/// Intent: "Importing a Word, RTF or RTFD file whose picture is a vector drawing (EMF or WMF) that holds chords reads those chords, or names the
/// file as not fully read, and a drawing without chords, such as a logo, still does not keep the song from being saved" (a song was saved
/// without the chords of such a drawing, and nothing said so).
struct WindowsDrawingTests {
    enum Holder: CaseIterable, Sendable { case word, rtf, rawRTF, rtfd }
    typealias Format = WindowsDrawingSample.Format

    /// The sheet of the other import tests with the drawing after its words.
    private func imported(_ drawing: Data, _ format: Format, in holder: Holder) throws -> ImportCandidate {
        let scratch = try Scratch()
        let isWMF = format == .wmf || format == .wmfWithoutItsHeader
        let kind = isWMF ? "wmetafile8" : "emfblip"
        let ending = format == .zippedEMF ? "emz" : isWMF ? "wmf" : "emf"
        let url: URL
        switch holder {
        case .word: url = try scratch.write(ImportSampleFiles.docx(with: drawing, named: "word/media/image1.\(ending)"), named: "grace.docx")
        case .rtf:
            let digits = drawing.map { String(format: "%02x", $0) }.joined()
            let words = ImportSampleFiles.amazingGrace.replacingOccurrences(of: "\n", with: "\\par\n")
            url = try scratch.write(Data("{\\rtf1\\ansi \(words)\\par\n{\\pict\\\(kind)\\picwgoal4000\\pichgoal4000 \(digits)}}".utf8), named: "grace.rtf")
        case .rawRTF:
            url = try scratch.write(ImportSampleFiles.rtf([.text(ImportSampleFiles.amazingGrace), .rawPicture(drawing, kind: kind)]), named: "grace.rtf")
        case .rtfd:
            let folder = try scratch.folder("grace.rtfd")
            try scratch.write(drawing, named: "image1.\(ending)", in: folder)
            url = try scratch.write(ImportSampleFiles.rtf, named: "TXT.rtf", in: folder).deletingLastPathComponent()
        }
        return SongImport.candidate(for: url)
    }

    private func expect(_ c: ImportCandidate, isSaved: Bool, _ name: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(c.problems == (isSaved ? [] : ["A picture in it could not be read"]), "\(name)", sourceLocation: sourceLocation)
        #expect((c.song != nil) == isSaved, "\(name)", sourceLocation: sourceLocation)
        if isSaved { #expect(c.song?.chart.chords == ImportSampleFiles.chords, "\(name)", sourceLocation: sourceLocation) }
    }

    static let chords = [
        ("chords over words", WindowsDrawingSample(text: ImportSampleFiles.secondVerse)),
        ("letter by letter", WindowsDrawingSample(text: ImportSampleFiles.secondVerse, isLetterByLetter: true)),
        ("in brackets", WindowsDrawingSample(text: "Through many [Am]dangers, toils and snares")),
        ("an intro", WindowsDrawingSample(text: "Intro: G  D/F#  Em  C")),
        ("a row of chords", WindowsDrawingSample(text: "| G / / / | D/F# / / / |")),
    ]

    @Test(arguments: Holder.allCases, Format.allCases)
    func aFileWithChordsInADrawingIsNamedAndNotSaved(_ holder: Holder, _ format: Format) throws {
        for (name, drawing) in Self.chords { expect(try imported(drawing.data(format), format, in: holder), isSaved: false, name) }
    }

    @Test(arguments: Holder.allCases, Format.allCases)
    func aFileWhoseDrawingHasNoChordsIsSaved(_ holder: Holder, _ format: Format) throws {
        let drawings = [
            ("a church's name", WindowsDrawingSample(text: "Grace Church\nSundays at ten", lineCount: 4)),
            ("a letter as a logo", WindowsDrawingSample(text: "G\nGrace Church")),
            ("a border", WindowsDrawingSample(lineCount: 4)),
            // Six strings and five frets a chord.
            ("the names over chord diagrams", WindowsDrawingSample(text: "G    D/F#    Em", lineCount: 33)),
        ]
        for (name, drawing) in drawings { expect(try imported(drawing.data(format), format, in: holder), isSaved: true, name) }
    }

    /// A drawing often holds nothing but a picture of a sheet, which is read as any other picture.
    @Test(arguments: [Format.emf, .wmf])
    func aPictureInADrawingIsLookedAtForChords(_ format: Format) throws {
        let sheet = WindowsDrawingSample(picture: ImportSampleFiles.picture(of: ImportSampleFiles.amazingGrace)).data(format)
        expect(try imported(sheet, format, in: .word), isSaved: false, "a sheet")
        let words = WindowsDrawingSample(picture: ImportSampleFiles.picture(of: ImportSampleFiles.lastWords)).data(format)
        expect(try imported(words, format, in: .word), isSaved: true, "words")
    }

    /// What a drawing that stops early held cannot be told, so its file is never saved as if it were whole.
    @Test(arguments: [Format.emf, .emfPlus, .wmf])
    func aFileWhoseDrawingIsCutShortIsNamedAndNotSaved(_ format: Format) throws {
        let whole = WindowsDrawingSample(text: "Grace Church").data(format)
        for left in [whole.count - 1, whole.count - 30, whole.count / 2] {
            expect(try imported(whole.prefix(left), format, in: .word), isSaved: false, "\(left) of \(whole.count) bytes")
        }
    }

    /// Intent: the review of this reader: a picture record that ends inside its own header stopped the app; "a damaged one is named".
    @Test(arguments: [16, 36, 38, 39, 40])
    func aFileWhosePictureRecordEndsTooSoonIsNamedAndNotSaved(_ size: Int) throws {
        let drawing = WindowsDrawingSample(text: "Grace Church", pictureRecordSize: size).data(.emfPlus)
        expect(try imported(drawing, .emfPlus, in: .word), isSaved: false, "a picture record of \(size) bytes")
    }
}
