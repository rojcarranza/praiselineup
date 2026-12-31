// One chord sheet, Amazing Grace, as every kind of file Add song reads, written the way each program writes it, so a test can bring
// the same sheet under any file name and in any folder. The sheet is the one SongImportTests has always read.

import PDFKit
import UIKit

@testable import PraiseLineup

enum ImportSampleFiles {
    /// Chords above the words, with the title, writer, key and tempo on top, as OnSong and plain text files hold it.
    static let amazingGrace = """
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

    /// The same words with the chords in brackets, as a ChordPro file holds it.
    static let amazingGraceChordPro = """
        {title: Amazing Grace}
        {artist: John Newton}
        {key: G}
        {tempo: 72}

        {start_of_verse: Verse 1}
        [G]Amazing [G7]grace, how [C]sweet the [G]sound
        That [Em]saved a wretch like [D]me
        {end_of_verse}
        """

    /// The chords every reading of the sheet finds, in order.
    static let chords = ["G", "G7", "C", "Em", "D"]

    /// The words of a sheet with no chord on it.
    static let wordsOnly = "Amazing Grace\nAmazing grace, how sweet the sound\nThat saved a wretch like me\n"

    /// A small .docx written the way Word does: a deflated zip holding word/document.xml, one paragraph per line.
    static let docx = Data(
        base64Encoded:
            "UEsDBBQAAAAIADW6Yl3muHRrXAAAAGIAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbBXMTQqAIBBA4auE+xxr0SJKL9EFRKYfylGcIer22fLxwZvcE6/mxsJHoll12ihnp+XNyE0V4lntInkE4LBj9KxTRqqyphK91CwbZB9OvyH0xgwQEgmStPI/FNgPUEsDBBQAAAAIADW6Yl2on6WZFQEAAFUDAAARAAAAd29yZC9kb2N1bWVudC54bWydk0tPAyEUhf/KDWstbRfWTDrTGB+TaOKqusfhtkwcuIRLi/XXyzSduHFhYHF4ng+Sc1lvvuwARwzck6vFYjYXgK4j3bt9Ld62T9e3Ajgqp9VADmtxQhabZp0qTd3BoouQAY6rVAsTo6+k5M6gVTwjjy7v7ShYFf"
            + "M07GWioH2gDpkz3w5yOZ/fSKt6J0bkB+nT2PtRwihnesVedflqH5AxHFE0d1Z9ZwC0IW+sZT7XjBrO6v+FeCbj4BVTJFcGeMFTBW2Zd4vWUwWrZZm9zPWeQ0ZYlJlbmFq7mkb3l4Uy4pThfszwCgwl4IQYIRoEpoPTZdxHe3neQ2E2RkVgdUQNClLA2BkY+k8E+1elyalq5e+PaH4AUEsBAhQDFAAAAAgANbpiXea4dGtcAAAAYgAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAMUAAAACAA1umJdqJ+lmRUBAABVAwAAEQAAAAAAAAAAAAAAgAGNAAAAd29yZC9kb2N1bWVudC54bWxQSwUGAAAAAAIAAgCAAAAA0QEAAAAA"
    )!

    /// The same Word file with a stored entry of `bytes` zeros added before the zip's directory, as a document with a large embedded picture is.
    static func docx(paddedBy bytes: Int) -> Data { docx(with: Data(count: bytes), named: "word/padding.bin") }

    /// The Word file with one more stored entry, as a picture between its words is at `word/media/`.
    static func docx(with extra: Data, named entryName: String) -> Data {
        let bytes = extra.count
        func le(_ value: Int, _ width: Int) -> [UInt8] { (0..<width).map { UInt8((value >> (8 * $0)) & 0xFF) } }
        let end = docx.count - 22
        let directoryStart = docx[end + 16..<end + 20].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        let name = Array(entryName.utf8)
        let local =
            [0x50, 0x4B, 0x03, 0x04] + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + le(0, 4) + le(bytes, 4) + le(bytes, 4)
            + le(name.count, 2) + le(0, 2)
        let entry =
            [0x50, 0x4B, 0x01, 0x02] + le(20, 2) + le(20, 2) + le(0, 2) + le(0, 2) + le(0, 4) + le(0, 4) + le(bytes, 4)
            + le(bytes, 4) + le(name.count, 2) + le(0, 2 + 2 + 2 + 2 + 4) + le(directoryStart, 4)
        var tail = Data(docx[end...])
        let count = Int(tail[10]) | Int(tail[11]) << 8
        let directorySize = (Int(tail[12]) | Int(tail[13]) << 8 | Int(tail[14]) << 16) + entry.count + name.count
        tail.replaceSubrange(8..<12, with: le(count + 1, 2) + le(count + 1, 2))
        tail.replaceSubrange(12..<16, with: le(directorySize, 4))
        tail.replaceSubrange(16..<20, with: le(directoryStart + local.count + name.count + bytes, 4))
        return Data(docx[..<directoryStart]) + Data(local + name) + extra + Data(docx[directoryStart..<end]) + Data(entry + name) + tail
    }

    static var rtf: Data {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let body = NSAttributedString(string: amazingGrace, attributes: [.font: font])
        return try! body.data(from: NSRange(location: 0, length: body.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    /// What an RTF file holds, in order: lines of text, and pictures stored as raw bytes, with the number of bytes the file gives for them.
    enum RTFPiece {
        case text(String)
        case rawPicture(Data, kind: String = "pngblip", count: String? = nil)
    }

    /// An RTF file as a program that stores its pictures raw writes it.
    static func rtf(_ pieces: [RTFPiece]) -> Data {
        var file = Data(#"{\rtf1\ansi\ansicpg1252\deff0{\fonttbl{\f0\fmodern Courier New;}}\f0\fs24 "#.utf8)
        for piece in pieces {
            switch piece {
            case .text(let lines): file += Data("\(lines)\n".replacingOccurrences(of: "\n", with: "\\par\n").utf8)
            case .rawPicture(let bytes, let kind, let count):
                file += Data(#"{\pict\\#(kind)\picwgoal4000\pichgoal4000\bin\#(count ?? String(bytes.count)) "#.utf8) + bytes + Data("}\\par\n".utf8)
            }
        }
        return file + Data("}".utf8)
    }

    /// An .rtfd package: a folder holding the text and its pictures, which is a file to the person who picks it.
    static var rtfd: FileWrapper {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let body = NSAttributedString(string: amazingGrace, attributes: [.font: font])
        return try! body.fileWrapper(from: NSRange(location: 0, length: body.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
    }

    /// A PDF with the sheet as selectable text.
    static var textPDF: Data { pdf(footer: []) }

    /// The same sheet with SongSelect's footer line, which with its key line is what makes a PDF a SongSelect sheet.
    static var songSelectPDF: Data { pdf(footer: ["", "CCLI Song # 1234567"]) }

    private static func pdf(footer: [String]) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            drawText((amazingGrace.components(separatedBy: "\n") + footer).joined(separator: "\n"))
        }
    }

    /// A song of two pages with its footer at the foot of both, as some publishers print it: with a CCLI number, or with only the song's name.
    static func pdfWithAFooterOnEveryPage(_ footer: String, title: String) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            for text in [amazingGrace.replacingOccurrences(of: "Amazing Grace\nJohn Newton", with: title), secondVerse] {
                context.beginPage()
                drawText(text)
                for (index, line) in footer.components(separatedBy: "\n").enumerated() {
                    (line as NSString).draw(at: CGPoint(x: 200, y: 700 + 12 * CGFloat(index)), withAttributes: [.font: UIFont.systemFont(ofSize: 8)])
                }
            }
        }
    }

    /// A sheet of text pages.
    static func pdf(pages: [String]) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            for text in pages {
                context.beginPage()
                drawText(text)
            }
        }
    }

    static let secondVerse = "Am            D7       G\nThrough many dangers, toils and snares"
    /// The chords the first page does not have.
    static let secondVerseChords = ["Am", "D7"]

    /// The sheet once on each page, as text or as a picture of it, as a scan added to a typed sheet makes.
    static func pdf(pagesAsText: [Bool]) -> Data {
        let picture = image
        return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            for isText in pagesAsText {
                context.beginPage()
                if isText { drawText(amazingGrace) } else { picture.draw(in: CGRect(x: 0, y: 0, width: 612, height: 459)) }
            }
        }
    }

    /// What can follow a sheet's last chords.
    enum SecondPage: CaseIterable, Sendable {
        case blank, logo, words, turnedWords, wordsInAShiftedBox, scannedWords, icons, shadedCover, nextSong
    }

    static let lastWords = "Sing the last line twice\nThen end softly and hold"

    static func textPDF(then second: SecondPage) -> Data {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            drawText(second == .nextSong ? amazingGrace + "\n\nCCLI Song # 1234567" : amazingGrace)
            context.beginPage()
            switch second {
            case .blank: break
            case .logo: UIBezierPath(ovalIn: CGRect(x: 280, y: 700, width: 40, height: 40)).fill()
            case .scannedWords: picture(of: lastWords).draw(in: CGRect(x: 0, y: 0, width: 612, height: 459))
            case .icons: for x in 0..<5 { UIBezierPath(ovalIn: CGRect(x: 60 + 40 * x, y: 60, width: 14, height: 14)).stroke() }
            case .shadedCover:
                let shades = CGGradient(colorsSpace: nil, colors: [UIColor.orange.cgColor, UIColor.blue.cgColor] as CFArray, locations: nil)!
                context.cgContext.drawLinearGradient(shades, start: .zero, end: CGPoint(x: 612, y: 792), options: [])
            case .nextSong:
                ("How Firm" as NSString).draw(at: CGPoint(x: 40, y: 20), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
                drawText("\nD         A\nHow firm a foundation, ye saints\n\nCCLI Song # 7654321")
            case .words, .turnedWords, .wordsInAShiftedBox: drawText(lastWords)
            }
        }
        let document = PDFDocument(data: data)!
        let page = document.page(at: 1)!
        if second == .turnedWords { page.rotation = 90 }
        if second == .wordsInAShiftedBox { page.setBounds(CGRect(x: -40, y: -40, width: 692, height: 832), for: .mediaBox) }
        return document.dataRepresentation()!
    }

    private static func drawText(_ text: String) {
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            (line as NSString).draw(
                at: CGPoint(x: 40, y: 40 + 16 * CGFloat(index)), withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)])
        }
    }

    /// The sheet drawn as a picture.
    static var image: UIImage { picture(of: amazingGrace) }

    static func picture(of text: String) -> UIImage {
        let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)
        let bounds = CGRect(x: 0, y: 0, width: 1200, height: 900)
        return UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            var y: CGFloat = 60
            for line in text.components(separatedBy: "\n") {
                (line as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                y += 60
            }
        }
    }

    /// The sheet's picture out of focus, as a hand that moved takes it.
    static func image(blurredBy sigma: Double) -> UIImage {
        let sharp = CIImage(image: image)!
        let soft = sharp.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: sharp.extent)
        return UIImage(cgImage: CIContext().createCGImage(soft, from: soft.extent)!)
    }

    static var png: Data { image.pngData()! }

    /// A PDF whose one page is the picture of the sheet, with no text layer.
    static var picturePDF: Data {
        let bounds = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let picture = image
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            picture.draw(in: bounds)
        }
    }
}
