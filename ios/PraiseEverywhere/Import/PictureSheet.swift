import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Vision

/// Reads a chord sheet that is a picture (a scanned or screenshot PDF, or a photo file): the recognised words keep the place
/// they have on the page, so the chords stay above the words they belong to, and the result goes through the same reader as
/// a pasted chords-above-words chart. Pages with two columns are read one column after the other.
enum PictureSheet {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "tif", "tiff"]

    /// One recognised piece of text with its box on the page, y measured from the top, all in points of the page.
    struct Piece: Hashable {
        var text: String
        var minX: CGFloat
        var maxX: CGFloat
        var minY: CGFloat
        var height: CGFloat
    }

    /// The text of a PDF whose pages are pictures, or nil when no text could be recognised.
    static func text(pdf url: URL) -> String? {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else { return nil }
        var pages: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let image = render(page) else { continue }
            let pieces = recognise(image)
            let text = layout(pieces)
            if !text.isEmpty { pages.append(text) }
        }
        return pages.isEmpty ? nil : pages.joined(separator: "\n\n")
    }

    /// The text of a picture file, or nil when no text could be recognised.
    static func text(image url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let raw = (properties?[kCGImagePropertyOrientation] as? UInt32) ?? 1
        let text = layout(recognise(image, orientation: CGImagePropertyOrientation(rawValue: raw) ?? .up))
        return text.isEmpty ? nil : text
    }

    /// A page drawn at about 3 times its size, white behind it, so small chords are sharp enough to recognise.
    private static func render(_ page: PDFPage) -> CGImage? {
        let box = page.bounds(for: .mediaBox)
        guard box.width > 0, box.height > 0 else { return nil }
        let scale: CGFloat = min(3, 4000 / max(box.width, box.height))
        let width = Int(box.width * scale), height = Int(box.height * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }

    private static func recognise(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) -> [Piece] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false // chord names and lyrics' own spellings are not words to correct
        guard (try? VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:]).perform([request])) != nil else { return [] }
        let turned = orientation.rawValue >= 5 // Vision reports boxes on the upright image, whose sides swap for sideways ones
        let width = CGFloat(turned ? image.height : image.width), height = CGFloat(turned ? image.width : image.height)
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox // normalised, origin bottom left
            return Piece(text: candidate.string, minX: box.minX * width, maxX: box.maxX * width,
                         minY: (1 - box.maxY) * height, height: box.height * height)
        }
    }

    /// Puts the pieces back on lines and columns of a monospaced page: one character wide is what the pieces average.
    static func layout(_ pieces: [Piece]) -> String {
        let pieces = pieces.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !pieces.isEmpty else { return "" }
        let widths = pieces.compactMap { piece -> CGFloat? in
            let count = piece.text.count
            return count >= 4 ? (piece.maxX - piece.minX) / CGFloat(count) : nil
        }.sorted()
        let character = widths.isEmpty ? 10 : widths[widths.count / 2]
        let heights = pieces.map(\.height).sorted()
        let lineHeight = heights[heights.count / 2]

        var out: [String] = []
        for column in columns(of: pieces, character: character) {
            for line in lines(of: column, lineHeight: lineHeight) {
                var text = ""
                for piece in line.sorted(by: { $0.minX < $1.minX }) {
                    let at = Int(((piece.minX - column.map(\.minX).min()!) / character).rounded())
                    if text.count < at { text += String(repeating: " ", count: at - text.count) }
                    else if !text.isEmpty, !text.hasSuffix(" ") { text += " " }
                    text += piece.text
                }
                out.append(text)
            }
            out.append("")
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Two columns when a gap about as wide as a few characters runs the full height between the left pieces and the right ones;
    /// the gap is found among the pieces that start right of the page's middle.
    private static func columns(of pieces: [Piece], character: CGFloat) -> [[Piece]] {
        let minX = pieces.map(\.minX).min()!, maxX = pieces.map(\.maxX).max()!
        guard maxX - minX > character * 40 else { return [pieces] }
        let mid = (minX + maxX) / 2
        // A right column starts where several pieces share a left edge near the middle and at most a title line crosses it.
        let starts = pieces.map(\.minX).filter { $0 > mid - character * 8 && $0 < mid + character * 8 }.sorted()
        var clusters: [(x: CGFloat, count: Int)] = []
        for x in starts {
            if let last = clusters.last, x - last.x <= character * 1.2 { clusters[clusters.count - 1].count += 1 } else { clusters.append((x, 1)) }
        }
        for cluster in clusters where cluster.count >= 4 {
            let boundary = cluster.x - character * 0.5
            // A title above the columns may run across the gap; it stays with the left column, which is read first.
            let crossing = pieces.filter { $0.minX < boundary - character && $0.maxX > boundary + character }
            if crossing.count <= 3 {
                let left = pieces.filter { $0.minX < boundary }, right = pieces.filter { $0.minX >= boundary }
                if left.count >= 4, right.count >= 4 { return [left, right] }
            }
        }
        return [pieces]
    }

    /// Pieces whose vertical middles sit within half a line height make one line, read top to bottom.
    private static func lines(of pieces: [Piece], lineHeight: CGFloat) -> [[Piece]] {
        var lines: [[Piece]] = []
        var middles: [CGFloat] = []
        for piece in pieces.sorted(by: { $0.minY < $1.minY }) {
            let middle = piece.minY + piece.height / 2
            if let last = middles.last, abs(middle - last) < lineHeight * 0.5 {
                lines[lines.count - 1].append(piece)
                middles[middles.count - 1] = (last + middle) / 2
            } else {
                lines.append([piece])
                middles.append(middle)
            }
        }
        return lines
    }
}
