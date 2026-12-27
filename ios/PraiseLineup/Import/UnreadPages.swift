import CoreGraphics
import Foundation
import ImageIO
import PDFKit

/// Parts of a sheet that hold chords no reader read. A PDF, Word or RTF file can carry some of a song as text and the rest as pictures of it:
/// the text alone reads as a whole song, and the chords in the pictures would be missing with nothing said. What the text leaves is looked at
/// as a picture sheet is read; a file with chords there is named in the review and never saved (PRD section 6.6 rule 26).
enum UnreadPages {
    /// The pages (from 0) of a PDF read by its text layer that hold chords the text does not. Once stopped, the pages not looked at count too.
    static func among(_ reading: SongSelectReading, of url: URL, isStopped: () -> Bool = { false }) -> [Int] {
        guard let document = PDFDocument(url: url) else { return Array(0..<max(1, reading.pageCount)) }
        return (0..<reading.pageCount).filter { index in
            if reading.pagesOfOthers.contains(index) { return false }
            if reading.pagesLeftOut.contains(index) || isStopped() { return true }
            return autoreleasepool {
                guard let page = document.page(at: index), let image = PictureSheet.render(page) else { return true }
                guard let rest = blanked(image, textBoxes(on: page, in: image)) else { return false }
                return holdsUnreadChords(rest, besideChords: !reading.pagesWithoutChords.contains(index))
            }
        }
    }

    /// Whether a picture holds a chord sheet's chords, or writing too poor to tell. `besideChords`: the text around it has chords of its own, so
    /// a row of chord names with no words under it is taken for the names over chord diagrams.
    static func holdsUnreadChords(_ image: CGImage, besideChords: Bool) -> Bool {
        let lines = PictureSheet.readLines(image)
        let read = PictureSheet.chart(pages: [(lines, CGSize(width: image.width, height: image.height))], previews: [])
        if besideChords {
            let rows = read?.sections.flatMap(\.lines) ?? []
            return rows.contains { row in row.segments.contains { $0.chord != nil } && row.segments.contains { $0.text.contains(where: \.isLetter) } }
        }
        return (read?.chordCount ?? 0) > 0 || isTooPoor(image, lines: lines)
    }

    /// Whether a page that gave no chord holds rows of writing the reader could make nothing of, as a blurred scan does. A letterhead is read,
    /// and icons, boxes and rings stand in one row or one column. A page lying on its side counts too: its words are read, its chords are not.
    static func isTooPoor(_ image: CGImage, lines: [PictureSheet.Line]) -> Bool {
        let long = lines.filter { $0.text.count >= 4 }
        let upended = long.filter { $0.maxY - $0.minY > $0.maxX - $0.minX }.count
        if upended >= 3 && upended * 2 > long.count || isOutOfFocus(image) { return true }
        let unread = Ink(image).unreadClusters(covered: lines.filter { $0.confidence >= 0.5 }.flatMap(\.covered)).sorted { $0.midY < $1.midY }
        var rows: [[CGRect]] = []
        for mark in unread {
            if let last = rows.last?.last, mark.midY - last.midY < max(mark.height, last.height) / 2 {
                rows[rows.count - 1].append(mark)
            } else {
                rows.append([mark])
            }
        }
        return rows.filter { $0.count >= 3 }.count >= 2
    }

    /// The pictures inside an RTFD, RTF or Word file, for `holdsUnreadChords`.
    static func holdsUnreadChords(inPictures pictures: [Data], besideChords: Bool) -> Bool {
        pictures.contains { data in
            autoreleasepool {
                guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = PictureSheet.upright(source, at: 0) else { return false }
                return holdsUnreadChords(image, besideChords: besideChords)
            }
        }
    }

    /// Whether nothing on the page has an edge: writing, rules and icons end within a pixel or two, a picture out of focus fades over many.
    /// Looked at a third of its size, which evens out a scan's grain. `Ink` finds no mark on such a page, and a reader makes nothing of it.
    static func isOutOfFocus(_ image: CGImage) -> Bool {
        let shrink = 3
        guard let page = GrayPage(image, shrunkBy: shrink) else { return true }
        var apart = [Int](repeating: 0, count: 256)
        var steps = apart
        for y in 0..<page.height {
            for i in (y * page.width)..<((y + 1) * page.width - 1) {
                apart[abs(Int(page.pixels[i]) - Int(page.paper))] += 1
                steps[abs(Int(page.pixels[i]) - Int(page.pixels[i + 1]))] += 1
            }
        }
        // The levels that the pixels of `leastInk` reach, so a speck or a staple decides nothing.
        let reached = { (counts: [Int]) in
            var seen = 0
            return counts.lastIndex {
                seen += $0
                return seen > leastInk / (shrink * shrink)
            } ?? 0
        }
        let contrast = reached(apart)
        return contrast > leastContrast && reached(steps) * 10 < contrast * 3
    }

    /// The page with its text painted over in the color of its paper, or nil when no more than specks is left.
    private static func blanked(_ image: CGImage, _ boxes: [CGRect]) -> CGImage? {
        guard let page = GrayPage(image) else { return image }
        page.context.setFillColor(gray: CGFloat(page.paper) / 255, alpha: 1)
        for box in boxes { page.context.fill(CGRect(x: box.minX, y: CGFloat(page.height) - box.maxY, width: box.width, height: box.height)) }
        var marks = 0
        for i in 0..<(page.width * page.height) where abs(Int(page.pixels[i]) - Int(page.paper)) > leastContrast {
            marks += 1
            if marks > leastInk { return page.context.makeImage() }
        }
        return nil
    }

    /// Pixels of a page drawn 3,200 high that differ from its paper: three small chords are over a thousand, the specks of a scan a few hundred.
    private static let leastInk = 500
    /// Levels of gray, of 256, between the paper and a mark on it.
    private static let leastContrast = 24

    /// A page drawn in gray, and the level of its paper: the middle one, whether the writing is dark on light or light on dark.
    private struct GrayPage {
        let width: Int, height: Int
        let context: CGContext
        let pixels: UnsafeMutablePointer<UInt8>
        let paper: UInt8

        init?(_ image: CGImage, shrunkBy shrink: Int = 1) {
            width = max(1, image.width / shrink)
            height = max(1, image.height / shrink)
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: 0),
                let data = context.data
            else { return nil }
            self.context = context
            pixels = data.bindMemory(to: UInt8.self, capacity: width * height)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            // An odd step, so the samples do not all fall in a few columns.
            let sample = stride(from: 0, to: width * height, by: 31).map { [pixels] in pixels[$0] }.sorted()
            paper = sample[sample.count / 2]
        }
    }

    /// The text layer's lines in pixels of the drawn page, y from the top, a little wider than the letters.
    private static func textBoxes(on page: PDFPage, in image: CGImage) -> [CGRect] {
        let bounds = page.bounds(for: .mediaBox)
        let turn = ((page.rotation % 360) + 360) % 360
        let scale = CGFloat(image.width) / (turn % 180 == 0 ? bounds.width : bounds.height)
        return (page.selection(for: bounds)?.selectionsByLine() ?? []).map { line in
            let box = line.bounds(for: page)
            let flat = CGRect(x: box.minX - bounds.minX, y: bounds.maxY - box.maxY, width: box.width, height: box.height).insetBy(dx: -2, dy: -2)
            let turned =
                switch turn {
                case 90: CGRect(x: bounds.height - flat.maxY, y: flat.minX, width: flat.height, height: flat.width)
                case 180: CGRect(x: bounds.width - flat.maxX, y: bounds.height - flat.maxY, width: flat.width, height: flat.height)
                case 270: CGRect(x: flat.minY, y: bounds.width - flat.maxX, width: flat.height, height: flat.width)
                default: flat
                }
            return turned.applying(CGAffineTransform(scaleX: scale, y: scale))
        }
    }
}

extension ImportCandidate {
    /// The candidate without its song when pages of the file (from 0) were left unread, which it names.
    func leavingOut(pages: [Int]) -> ImportCandidate {
        guard !pages.isEmpty else { return self }
        let numbers = pages.map { String($0 + 1) }.joined(separator: ", ")
        return leavingOut(
            because: pages.count == 1
                ? String(localized: "Page \(numbers) could not be read fully") : String(localized: "Pages \(numbers) could not be read fully"))
    }

    func leavingOut(because problem: String) -> ImportCandidate {
        var left = self
        left.song = nil
        left.picture = nil
        left.problems.append(problem)
        return left
    }
}
