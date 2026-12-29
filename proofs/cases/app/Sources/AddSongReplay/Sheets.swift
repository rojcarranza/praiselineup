import AppKit
import PDFKit
import UniformTypeIdentifiers

/// A page of a PDF chord sheet as programs, scanners and phones write it.
enum SheetPage: String, Sendable {
    case text, picture, blank
    /// Pictures of the sheet that are harder to read: light on dark, gray on white, so far out of focus that nothing
    /// is read, a little less so that some of it is, lying on its side, lying on its side with the
    /// PDF saying to turn it, and in a page box that does not start at zero.
    case dark, pale, blurred, soft, sideways, turned, shifted
    /// The first line of chords and words as text, the rest a picture under it.
    case mixed
    /// A scan with its words as invisible text over it, as scanner apps save one, whose text lacks a row of chords.
    case searchable
}

/// The sheet's two pages.
private let verses = [
    [
        "Amazing Grace", "John Newton", "Key: G", "", "Verse 1", "G         G7        C      G", "Amazing grace, how sweet the sound", "Em       D",
        "That saved a wretch like me",
    ],
    ["Verse 2", "G         C         G", "Twas grace that taught my heart to fear", "Am        D7        G", "And grace my fears relieved"],
]
/// Every chord as each page writes it, in order.
let writtenChords = [["G", "G7", "C", "G", "Em", "D"], ["G", "C", "G", "Am", "D7", "G"]]

/// The lines a SongSelect sheet ends with.
private let footer = ["", "CCLI Song # 22025", "John Newton", "Public Domain", "CCLI License # 1234567"]

private let paper = CGRect(x: 0, y: 0, width: 612, height: 792)

/// A PDF on the clipboard, as `PastedClipboard` hands it over: a file in a folder of its own, which the import removes.
func pastedPDF(_ pages: [SheetPage], footerOnFirst: Bool = false) throws -> URL {
    // Two files: a document written over a file that is there is now and then damaged, which failed about one replay in twenty.
    let drawn = try folder().appendingPathComponent("drawn.pdf")
    var box = paper
    let pdf = CGContext(drawn as CFURL, mediaBox: &box, nil)!
    for (index, page) in pages.enumerated() {
        let lines = verses[index] + (footerOnFirst && index == 0 ? footer : [])
        // A sideways scan on a page as wide as the paper is tall.
        var wide = CGRect(x: 0, y: 0, width: paper.height, height: paper.width)
        pdf.beginPDFPage(page == .turned ? [kCGPDFContextMediaBox: Data(bytes: &wide, count: MemoryLayout<CGRect>.size)] as CFDictionary : nil)
        switch page {
        case .text: draw(lines, scale: 1, in: pdf)
        case .blank: break
        case .picture, .shifted: pdf.draw(picture(of: lines), in: paper)
        case .dark: pdf.draw(picture(of: lines, ink: .white, on: .black), in: paper)
        case .pale: pdf.draw(picture(of: lines, ink: NSColor(white: 0.72, alpha: 1)), in: paper)
        case .blurred: pdf.draw(blurred(picture(of: lines), by: 14), in: paper)
        case .soft: pdf.draw(blurred(picture(of: lines, scale: 5), by: 7), in: paper)
        case .sideways, .turned:
            pdf.draw(changed(CIImage(cgImage: picture(of: lines)).oriented(.left)), in: page == .turned ? wide : paper)
        case .searchable:
            // Low on the page: the check reads only the part with ink, and has to keep the typed lines in step with it.
            let low = Array(repeating: "", count: 20) + lines
            pdf.draw(picture(of: low), in: paper)
            let row = low.lastIndex { $0.contains("D") && !$0.contains("a") }!
            draw(low.enumerated().map { $0.offset == row ? "" : $0.element }, scale: 1, ink: .clear, in: pdf)
        case .mixed:
            let typed = lines.firstIndex { $0.contains("grace") }! + 1
            draw(Array(lines[..<typed]), scale: 1, in: pdf)
            pdf.draw(picture(of: Array(lines[typed...])), in: paper.offsetBy(dx: 0, dy: -400))
        }
        pdf.endPDFPage()
    }
    pdf.closePDF()
    let document = PDFDocument(url: drawn)!
    for (index, page) in pages.enumerated() {
        if page == .turned { document.page(at: index)!.rotation = 90 }
        if page == .shifted { document.page(at: index)!.setBounds(CGRect(x: -200, y: -200, width: 812, height: 992), for: .mediaBox) }
    }
    let url = drawn.deletingLastPathComponent().appendingPathComponent("grace.pdf")
    document.write(to: url)
    return url
}

/// Where the song's second verse can stand as text after its first, other than plainly on the next page.
enum SecondVerse: String, Sendable {
    case underTheFooter, onThePageAfterTheFooter, inAnotherKey, overAFooterOfItsOwn
}

func pastedPDF(_ verse: SecondVerse) throws -> URL {
    let pages =
        switch verse {
        case .underTheFooter: [verses[0] + footer + [""] + verses[1]]
        case .onThePageAfterTheFooter: [verses[0] + footer, verses[1], ["Key: D", "CCLI Song # 1234567", ""] + verses[1]]
        case .inAnotherKey: [verses[0], ["Key: A", ""] + verses[1]]
        case .overAFooterOfItsOwn: verses.map { $0 + footer }
        }
    let url = try folder().appendingPathComponent("grace.pdf")
    var box = paper
    let pdf = CGContext(url as CFURL, mediaBox: &box, nil)!
    for lines in pages {
        pdf.beginPDFPage(nil)
        draw(lines, scale: 1, in: pdf)
        pdf.endPDFPage()
    }
    pdf.closePDF()
    return url
}

/// A file of more than one part picked in Files: its first page as text with a picture of its second, or one picture file of both.
enum SheetFile: String, Sendable {
    case textWithAPicture, richTextWithAPicture, pictureOfTwoPages
    /// The picture stands in the file as raw bytes, not as digits.
    case richTextWithARawPicture
    /// The same file as the text of an .rtfd package, whose pictures are usually files beside the text.
    case packageWithARawPicture
    /// Both pages as text, with a raw picture that holds no chords between them.
    case richTextGoingOnAfterARawPicture
}

func pickedFile(_ kind: SheetFile) throws -> URL {
    switch kind {
    case .textWithAPicture:
        let url = try folder().appendingPathComponent("grace.rtfd")
        let words = NSMutableAttributedString(string: verses[0].joined(separator: "\n") + "\n", attributes: [.font: NSFont(name: "Menlo", size: 12)!])
        let png = NSBitmapImageRep(cgImage: picture(of: verses[1])).representation(using: .png, properties: [:])!
        let file = FileWrapper(regularFileWithContents: png)
        file.preferredFilename = "verse 2.png"
        words.append(NSAttributedString(attachment: NSTextAttachment(fileWrapper: file)))
        let whole = NSRange(location: 0, length: words.length)
        try words.fileWrapper(from: whole, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd]).write(to: url, originalContentsURL: nil)
        return url
    case .richTextWithAPicture:
        let url = try folder().appendingPathComponent("grace.rtf")
        let png = NSBitmapImageRep(cgImage: picture(of: verses[1])).representation(using: .png, properties: [:])!
        // The digits stand on lines of 64 bytes, as word processors write them.
        let digits = png.enumerated().map { ($0.offset % 64 == 0 ? "\n" : "") + String(format: "%02x", $0.element) }.joined()
        let words = verses[0].joined(separator: "\\par\n")
        try Data("{\\rtf1\\ansi \(words)\\par\n{\\pict\\pngblip\\picw1836\\pich2376\(digits)}}".utf8).write(to: url)
        return url
    case .richTextWithARawPicture, .packageWithARawPicture, .richTextGoingOnAfterARawPicture:
        let isPackage = kind == .packageWithARawPicture
        let url = try folder().appendingPathComponent(isPackage ? "grace.rtfd" : "grace.rtf")
        if isPackage { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
        let goesOn = kind == .richTextGoingOnAfterARawPicture
        // The system's reader takes braces among the raw bytes for the file's own, so these end the text at the picture.
        let bytes =
            goesOn
            ? Data(repeating: UInt8(ascii: "}"), count: 64)
            : NSBitmapImageRep(cgImage: picture(of: verses[1])).representation(using: .png, properties: [:])!
        let words = verses.map { $0.joined(separator: "\\par\n") }
        var file = Data("{\\rtf1\\ansi \(words[0])\\par\n{\\pict\\\(goesOn ? "wmetafile8" : "pngblip")\\bin\(bytes.count) ".utf8)
        file += bytes + Data("}\\par\n\(goesOn ? words[1] : "")}".utf8)
        try file.write(to: isPackage ? url.appendingPathComponent("TXT.rtf") : url)
        return url
    case .pictureOfTwoPages:
        let url = try folder().appendingPathComponent("grace.tiff")
        let tiff = CGImageDestinationCreateWithURL(url as CFURL, UTType.tiff.identifier as CFString, 2, nil)!
        for lines in verses { CGImageDestinationAddImage(tiff, picture(of: lines), nil) }
        CGImageDestinationFinalize(tiff)
        return url
    }
}

private func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-replay-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

private func picture(of lines: [String], scale: CGFloat = 3, ink: NSColor = .black, on paper: NSColor = .white) -> CGImage {
    let context = CGContext(
        data: nil, width: 1836, height: 2376, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(paper.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 1836, height: 2376))
    draw(lines, scale: scale, height: 2376, ink: ink, in: context)
    return context.makeImage()!
}

private func blurred(_ image: CGImage, by sigma: Double) -> CGImage {
    let sharp = CIImage(cgImage: image)
    return changed(sharp.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: sharp.extent))
}

private func changed(_ image: CIImage) -> CGImage { CIContext().createCGImage(image, from: image.extent)! }

private func draw(_ lines: [String], scale: CGFloat, height: CGFloat = paper.height, ink: NSColor = .black, in context: CGContext) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let font = NSFont(name: "Menlo", size: 12 * scale)!
    for (index, line) in lines.enumerated() {
        (line as NSString).draw(
            at: CGPoint(x: 40 * scale, y: height - (60 + CGFloat(index) * 16) * scale), withAttributes: [.font: font, .foregroundColor: ink])
    }
    NSGraphicsContext.restoreGraphicsState()
}
