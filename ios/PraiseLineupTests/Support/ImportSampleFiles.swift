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

    static var rtf: Data {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let body = NSAttributedString(string: amazingGrace, attributes: [.font: font])
        return try! body.data(from: NSRange(location: 0, length: body.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    /// An .rtfd package: a folder holding the text and its pictures, which is a file to the person who picks it.
    static var rtfd: FileWrapper {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let body = NSAttributedString(string: amazingGrace, attributes: [.font: font])
        return try! body.fileWrapper(from: NSRange(location: 0, length: body.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
    }

    /// A PDF with the sheet as selectable text.
    static var textPDF: Data {
        let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            context.beginPage()
            var y: CGFloat = 40
            for line in amazingGrace.components(separatedBy: "\n") {
                (line as NSString).draw(at: CGPoint(x: 40, y: y), withAttributes: [.font: font])
                y += 16
            }
        }
    }

    /// The sheet drawn as a picture.
    static var image: UIImage {
        let font = UIFont.monospacedSystemFont(ofSize: 40, weight: .regular)
        let bounds = CGRect(x: 0, y: 0, width: 1200, height: 900)
        return UIGraphicsImageRenderer(bounds: bounds).image { context in
            UIColor.white.setFill()
            context.fill(bounds)
            var y: CGFloat = 60
            for line in amazingGrace.components(separatedBy: "\n") {
                (line as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [.font: font, .foregroundColor: UIColor.black])
                y += 60
            }
        }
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
