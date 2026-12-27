import AppKit
import PDFKit

/// A page of a PDF chord sheet as programs and scanners write it: its text, a picture of it, or nothing.
enum SheetPage: String, CaseIterable, Sendable {
    case text, picture, blank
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

/// A PDF on the clipboard, as `PastedClipboard` hands it over: a file in a folder of its own, which the import removes.
func pastedPDF(_ pages: [SheetPage]) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pl-replay-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent("grace.pdf")
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let pdf = CGContext(url as CFURL, mediaBox: &box, nil)!
    for (page, lines) in zip(pages, verses) {
        pdf.beginPDFPage(nil)
        switch page {
        case .text: draw(lines, scale: 1, in: pdf)
        case .picture: pdf.draw(picture(of: lines), in: box)
        case .blank: break
        }
        pdf.endPDFPage()
    }
    pdf.closePDF()
    return url
}

private func picture(of lines: [String]) -> CGImage {
    let context = CGContext(
        data: nil, width: 1836, height: 2376, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(.white)
    context.fill(CGRect(x: 0, y: 0, width: 1836, height: 2376))
    draw(lines, scale: 3, in: context)
    return context.makeImage()!
}

private func draw(_ lines: [String], scale: CGFloat, in context: CGContext) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let font = NSFont(name: "Menlo", size: 12 * scale)!
    for (index, line) in lines.enumerated() {
        (line as NSString).draw(
            at: CGPoint(x: 40 * scale, y: (732 - CGFloat(index) * 16) * scale), withAttributes: [.font: font, .foregroundColor: NSColor.black])
    }
    NSGraphicsContext.restoreGraphicsState()
}
