import Accelerate
import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import os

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
                let typed = textBoxes(on: page, in: image)
                guard let rest = blanked(image, typed.map(\.box)) else { return false }
                guard !reading.pagesWithoutChords.contains(index) else { return holdsUnreadChords(rest.page, besideChords: false) }
                // Most sheets leave only a logo, and reading the whole page for it takes a second or more.
                let part = rest.ink.insetBy(dx: -margin, dy: -margin).intersection(CGRect(x: 0, y: 0, width: rest.page.width, height: rest.page.height))
                guard part.width * part.height * 4 < CGFloat(rest.page.width * rest.page.height), let piece = rest.page.cropping(to: part) else {
                    return holdsUnreadChords(rest.page, besideChords: true, typed: typed, read: readOnce)
                }
                return holdsUnreadChords(
                    piece, besideChords: true,
                    typed: typed.map { TypedLine(box: $0.box.offsetBy(dx: -part.minX, dy: -part.minY), isWords: $0.isWords) },
                    read: readOnce)
            }
        }
    }

    /// Whether a picture holds a chord sheet's chords, or writing too poor to tell. `besideChords`: the text around it has chords of its own, so
    /// a row of chord names with no words under it, in the picture or `typed`, is taken for the names over chord diagrams.
    static func holdsUnreadChords(
        _ image: CGImage, besideChords: Bool, typed: [TypedLine] = [], read: (CGImage) -> [PictureSheet.Line]? = { PictureSheet.readLines($0) }
    ) -> Bool {
        guard let lines = read(image) else { return true }
        let chart = PictureSheet.chart(pages: [(lines, CGSize(width: image.width, height: image.height))], previews: [])
        if besideChords {
            let rows = chart?.sections.flatMap(\.lines) ?? []
            return rows.contains { row in row.segments.contains { $0.chord != nil } && row.segments.contains { $0.text.contains(where: \.isLetter) } }
                || lines.contains { isChordRow($0, over: typed) }
        }
        return (chart?.chordCount ?? 0) > 0 || isTooPoor(image, lines: lines)
    }

    /// What was read of the last pages, by their pixels: a folder of sheets from one source leaves the same logo on every page, and reading it
    /// takes longer than the rest of the sheet.
    private static let readings = OSAllocatedUnfairLock(initialState: [SHA256Digest: [PictureSheet.Line]]())
    private static let mostReadings = 32

    /// `PictureSheet.readLines` for a page in gray, read once for the same pixels. A failure is not kept.
    private static func readOnce(_ page: CGImage) -> [PictureSheet.Line]? {
        guard let gray = GrayPage(page) else { return PictureSheet.readLines(page) }
        var hash = SHA256()
        hash.update(data: Data("\(gray.width)x\(gray.height)".utf8))
        hash.update(bufferPointer: UnsafeRawBufferPointer(start: gray.pixels, count: gray.width * gray.height))
        let key = hash.finalize()
        if let known = readings.withLock({ $0[key] }) { return known }
        guard let lines = PictureSheet.readLines(page) else { return nil }
        readings.withLock {
            if $0.count >= mostReadings { $0.removeAll() }
            $0[key] = lines
        }
        return lines
    }

    /// Whether a page read as a picture has chords the app cannot name: it gave none and is too poor to tell, or it is so far out of focus that
    /// words the reader found no longer stand out from the paper. It finds some of the chords there, and nothing shows which it left.
    static func isUnread(_ image: CGImage, lines: [PictureSheet.Line]) -> Bool {
        let chart = PictureSheet.chart(pages: [(lines, CGSize(width: image.width, height: image.height))], previews: [])
        guard (chart?.chordCount ?? 0) > 0 else { return isTooPoor(image, lines: lines) }
        guard isOutOfFocus(image) else { return false }
        let ink = Ink(image)
        return lines.flatMap(\.covered).contains { !ink.isDark(in: $0) }
    }

    /// Whether the line is chords standing right over typed words: a scan whose text layer missed the row, or chords drawn or written in by hand.
    private static func isChordRow(_ line: PictureSheet.Line, over typed: [TypedLine]) -> Bool {
        let tokens = line.text.split(separator: " ").map(String.init)
        guard line.confidence >= 0.5, !tokens.isEmpty, tokens.allSatisfy(SongSelectPDF.isChord) else { return false }
        let middle = (line.minY + line.maxY) / 2
        let below = typed.filter { $0.box.midY > middle && $0.box.minX < line.maxX && $0.box.maxX > line.minX }.min { $0.box.minY < $1.box.minY }
        return below.map { $0.isWords && $0.box.minY - line.maxY < $0.box.height } ?? false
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

    /// The same for a picture between the words of an RTFD, RTF or Word file. One that is neither a picture the system decodes nor a Windows
    /// drawing counts as none.
    static func holdsUnreadChords(_ picture: Data) -> Bool {
        autoreleasepool {
            if let drawing = WindowsDrawing(picture) { return drawing.holdsChords || drawing.pictures.contains(where: holdsUnreadChords) }
            guard let source = CGImageSourceCreateWithData(picture as CFData, nil), let image = PictureSheet.upright(source, at: 0) else { return false }
            return holdsUnreadChords(image, besideChords: true)
        }
    }

    /// Whether nothing on the page has an edge: writing, rules and icons end within a pixel or two, writing out of focus fades over many, and
    /// the shades of a cover or uneven light over far more, which is no writing.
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
        let step = reached(steps)
        return contrast > leastContrast && step * 10 < contrast * 3 && step * 40 >= contrast
    }

    /// The page with its text painted over in the color of its paper, and where the ink that is left stands; nil when no more than specks is left.
    private static func blanked(_ image: CGImage, _ boxes: [CGRect]) -> (page: CGImage, ink: CGRect)? {
        guard let page = GrayPage(image) else { return (image, CGRect(x: 0, y: 0, width: image.width, height: image.height)) }
        page.context.setFillColor(gray: CGFloat(page.paper) / 255, alpha: 1)
        for box in boxes { page.context.fill(CGRect(x: box.minX, y: CGFloat(page.height) - box.maxY, width: box.width, height: box.height)) }
        guard page.marks(in: CGRect(x: 0, y: 0, width: page.width, height: page.height)) > leastInk, let drawn = page.context.makeImage() else { return nil }
        let rows = stride(from: 0, to: page.height, by: strip).filter { page.marks(in: CGRect(x: 0, y: $0, width: page.width, height: strip)) > 0 }
        let columns = stride(from: 0, to: page.width, by: strip).filter { page.marks(in: CGRect(x: $0, y: 0, width: strip, height: page.height)) > 0 }
        guard let top = rows.first, let bottom = rows.last, let left = columns.first, let right = columns.last else { return nil }
        return (drawn, CGRect(x: left, y: top, width: right - left + strip, height: bottom - top + strip))
    }

    /// Pixels of a page drawn 3,200 high that differ from its paper: three small chords are over a thousand, the specks of a scan a few hundred.
    private static let leastInk = 500
    /// Paper kept around the ink, in pixels of the same page: a reader finds no writing that touches the edge of its picture.
    private static let margin: CGFloat = 60
    /// Pixels in the bands the ink is looked for in, across and down.
    private static let strip = 32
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
            var seen = 0
            let half = width * height / 2
            let middle = Self.levels(pixels, width: width, height: height, rowBytes: width).firstIndex {
                seen += $0
                return seen > half
            }
            paper = UInt8(middle ?? 255)
        }

        /// How many pixels of a part of the page, y from the top, stand out from its paper.
        func marks(in part: CGRect) -> Int {
            let part = part.intersection(CGRect(x: 0, y: 0, width: width, height: height))
            guard !part.isEmpty else { return 0 }
            let start = pixels + Int(part.minY) * width + Int(part.minX)
            let levels = Self.levels(start, width: Int(part.width), height: Int(part.height), rowBytes: width)
            return levels.indices.filter { abs($0 - Int(paper)) > leastContrast }.reduce(0) { $0 + levels[$1] }
        }

        /// How many pixels have each level of gray. Counted by vImage: a loop over a page's seven million takes over a second in a debug build.
        private static func levels(_ start: UnsafeMutablePointer<UInt8>, width: Int, height: Int, rowBytes: Int) -> [Int] {
            var part = vImage_Buffer(data: start, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
            var levels = [vImagePixelCount](repeating: 0, count: 256)
            vImageHistogramCalculation_Planar8(&part, &levels, vImage_Flags(kvImageNoFlags))
            return levels.map { Int($0) }
        }
    }

    /// A line of the text layer, and whether it holds words and not only chords.
    struct TypedLine {
        var box: CGRect
        var isWords: Bool
    }

    /// The text layer's lines in pixels of the drawn page, y from the top, a little wider than the letters.
    private static func textBoxes(on page: PDFPage, in image: CGImage) -> [TypedLine] {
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
            let words = (line.string ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
            return TypedLine(
                box: turned.applying(CGAffineTransform(scaleX: scale, y: scale)),
                isWords: words.contains { $0.contains(where: \.isLetter) && !SongSelectPDF.isChord($0) })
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
