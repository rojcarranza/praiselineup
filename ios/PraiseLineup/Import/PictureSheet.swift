import ChordKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Reads a chord sheet that is a picture (a picture-only PDF, a photo file or a photo from Photos). Apple's on-device text
/// recognition gives every word its box on the page; the words go back on lines and columns, small marks the first look left
/// unread are looked at again, and the chart is built with the same line kinds and chord placement as a SongSelect PDF.
/// Nothing leaves the phone and nothing is kept: the picture is read where it is and only the chart text is saved.
enum PictureSheet {

    /// The longest side, in pixels, a picture is read at; a bigger photo is scaled down first.
    static let readSize = 3200

    /// One word of a line with its own box. `reread` is true for a word read in a second look at ink the first look left, or changed by a
    /// repair; the check page marks its chords, and no others of its row.
    struct Word {
        var text: String
        var rect: CGRect
        var reread = false
    }

    /// One recognised line: every letter with the left and right edge of its word spread over it, in pixels, y from the top.
    struct Line {
        var text: String
        var letters: [Letter]
        var minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat
        var confidence: Float
        /// A tall observation can hold two lines of writing (chords written above the words), and the words' boxes say which line each
        /// belongs to.
        var words: [Word] = []
        /// True when any of its letters was read again or changed by a repair.
        var reread: Bool { letters.contains(where: \.reread) }
        /// What the line covers on the page: its words' boxes, which hug slanted writing closer than the line's own box.
        var covered: [CGRect] {
            words.isEmpty
                ? [CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)]
                : words.map { $0.rect.insetBy(dx: -$0.rect.height * 0.3, dy: -$0.rect.height * 0.1) }
        }

        /// The line at the foot of its box. Letters as narrow as the page's others are as low as the others too, so a box twice as tall
        /// has taken in the chords above the words, which touch them and leave no clear paper to split the box at.
        func lowered(to height: CGFloat) -> Line {
            var line = self
            line.minY = maxY - height
            for index in words.indices {
                line.words[index].rect = CGRect(x: words[index].rect.minX, y: words[index].rect.maxY - height, width: words[index].rect.width, height: height)
            }
            return line
        }
    }

    struct Letter {
        var char: Character
        var minX: CGFloat
        var maxX: CGFloat
        /// Its word's `reread`.
        var reread = false
    }

    /// What a picture holds as a chart: the sections, the title and key it says, and which chords the reader was unsure of.
    struct Reading {
        var sections: [ChartSectionModel] = []
        var title: String?
        var key: String?
        /// Positions (in reading order) of the chords the reader was unsure of; the check page marks them.
        var unsureChords: Set<Int> = []
        /// The pages as small pictures for the check page; never saved.
        var previews: [CGImage] = []
        /// Pages with writing too poor to read, or that could not be drawn, counted from 0.
        var unreadPages: [Int] = []
        var chordCount: Int { sections.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.segments.filter { $0.chord != nil }.count } } }
    }

    // MARK: Entry points

    /// The chart of a PDF whose pages are pictures, or nil when no text could be recognised.
    static func read(pdf url: URL) -> Reading? {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else { return nil }
        return read(images: (0..<document.pageCount).lazy.map { document.page(at: $0).flatMap(render) })
    }

    /// The chart of a picture file, or nil when no text could be recognised.
    static func read(image url: URL) -> Reading? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return read(source: source)
    }

    /// The chart of a picture held in memory (a photo from Photos), or nil when no text could be recognised.
    static func read(imageData data: Data) -> Reading? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return read(source: source)
    }

    /// The chart of pages scanned together with the camera, upright, in the order scanned: they make one song, as a PDF's pages do.
    /// `progress` hears the number of pages read so far.
    static func read(pages: [CGImage], progress: (Int) -> Void = { _ in }, isStopped: () -> Bool = { false }) -> Reading? {
        read(images: pages.lazy.map { fitted($0, longest: CGFloat(readSize)) }, progress: progress, isStopped: isStopped)
    }

    private static func read(source: CGImageSource) -> Reading? {
        // A TIFF from a scanner can hold every page of the sheet; the other kinds hold more than one picture only as an animation or a small copy.
        let isTIFF = CGImageSourceGetType(source).map { $0 as String == UTType.tiff.identifier } ?? false
        guard let first = upright(source, at: 0) else { return nil }
        guard isTIFF else { return read(images: [first] as [CGImage?]) }
        let whole = size(of: source, at: 0)
        // A small copy of the first page is for a file browser to show.
        let pages = (1..<max(1, CGImageSourceGetCount(source))).filter { size(of: source, at: $0).height * 2 > whole.height }
        return read(images: ([0] + pages).lazy.map { $0 == 0 ? first : upright(source, at: $0) })
    }

    private static func size(of source: CGImageSource, at index: Int) -> CGSize {
        let facts = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        return CGSize(width: facts?[kCGImagePropertyPixelWidth] as? Int ?? 0, height: facts?[kCGImagePropertyPixelHeight] as? Int ?? 0)
    }

    /// The picture upright whatever the camera's orientation and no bigger than the size the reader works at.
    static func upright(_ source: CGImageSource, at index: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: readSize,
        ]
        // The source keeps every page it has decoded until told not to, which a long TIFF has no room for.
        defer { CGImageSourceRemoveCacheAtIndex(source, index) }
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    /// The chart of a sheet's pages, each drawn when it is its turn; nil for one that cannot be drawn.
    private static func read(images: some Sequence<CGImage?>, progress: (Int) -> Void = { _ in }, isStopped: () -> Bool = { false }) -> Reading? {
        var pages: [(lines: [Line], size: CGSize)] = []
        var previews: [CGImage] = []
        var unread: [Int] = []
        var next = images.makeIterator()
        var index = 0
        // A page already being read finishes; the next one is not started.
        while !isStopped() {
            let isLast = autoreleasepool {
                guard let drawn = next.next() else { return true }
                if let image = drawn, let lines = readLines(image) {
                    let page = (lines: lines, size: CGSize(width: image.width, height: image.height))
                    pages.append(page)
                    if UnreadPages.isUnread(image, lines: lines) { unread.append(index) }
                    if let small = preview(image) { previews.append(small) }
                } else {
                    unread.append(index)
                }
                return false
            }
            if isLast { return chart(pages: pages, previews: previews, unread: unread) }
            index += 1
            progress(index)
        }
        return nil
    }

    /// A page drawn at about 3 times its size, white behind it, so small chords are sharp enough to recognise.
    static func render(_ page: PDFPage) -> CGImage? {
        // PDFKit draws a turned page turned, so its width and height change places.
        var size = page.bounds(for: .mediaBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        guard size.width > 0, size.height > 0 else { return nil }
        let scale: CGFloat = min(4, CGFloat(readSize) / max(size.width, size.height))
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        // PDFKit moves the box's corner to the origin itself; moving it here too cuts a strip off a page whose box starts elsewhere.
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }

    /// The page as a picture of at most 1400 pixels, for the check page.
    private static func preview(_ image: CGImage) -> CGImage? { fitted(image, longest: 1400) }

    /// The picture scaled down so its longest side is at most `longest` pixels, on white; a smaller one is drawn at its own size.
    private static func fitted(_ image: CGImage, longest: CGFloat) -> CGImage? {
        let scale = min(1, longest / CGFloat(max(image.width, image.height)))
        let width = max(1, Int(CGFloat(image.width) * scale))
        let height = max(1, Int(CGFloat(image.height) * scale))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    // MARK: Recognition

    /// The lines of one page, or nil when the text reader failed on it, which is no empty page: the first look, then a second look at the ink it left, then lone marks matched to chords already read.
    /// `firstLook` stands in for the whole-page look with the lines another device's reader returned for the same picture: the Mac's
    /// reader measures lines differently from the simulator's, and a test replays the Mac's reading through every later step.
    static func readLines(_ image: CGImage, firstLook: [Line]? = nil) -> [Line]? {
        blocking { try? await lines(of: image, firstLook: firstLook) }
    }

    /// The looks that need nothing from each other run at the same time: the whole page, its six tiles and the search for ink, then
    /// every unread cluster. What each look adds is still decided in the order they ran one after another, so the page reads the same.
    private static func lines(of image: CGImage, firstLook: [Line]?) async throws -> [Line] {
        let tiles = tileRects(of: image)
        async let whole = wholePage(image, given: firstLook)
        async let tileReads = recognise(tiles.map { image.cropping(to: $0) })
        let ink = Ink(image)
        var lines = try await whole
        guard !lines.isEmpty else { return [] }
        lines = try await rowByRow(lines, image: image, ink: ink)
        lines += kept(try await tileReads, from: tiles, known: lines)
        // A line with no letter in it ("~") has named no writing, and an m by itself is the end of a chord whose letter was not read: the
        // ink under them is still unread.
        lines.removeAll { !matches($0.text, #"[\p{L}\p{N}#|-]"#) || $0.text == "m" }
        let unread = ink.unreadClusters(covered: lines.flatMap(\.covered))
        let rereads = try await recognise(unread.map { crop(image, $0, pad: Int($0.height)) })
        for (cluster, got) in zip(unread, rereads) {
            for line in onPage(got, readIn: cluster) { if let new = withoutRepeats(line, over: lines) { lines.append(new) } }
        }
        guard !lines.isEmpty else { return [] }
        let heights = lines.map { $0.maxY - $0.minY }.sorted()
        let usual = heights[heights.count / 2]
        // A stroke many times as wide as it is tall is a rule or a line drawn under the words.
        let marks = ink.unreadClusters(covered: lines.flatMap(\.covered)).map(ink.whole).filter { $0.height > usual * 0.4 && $0.width < $0.height * 12 }
        lines += try await namedMarks(marks, in: image, ink: ink)
        lines += ink.matchLoneMarks(lines: lines)
        return try await lookedAgain(droppingEchoes(lines), in: image, ink: ink)
    }

    private static func wholePage(_ image: CGImage, given: [Line]?) async throws -> [Line] {
        if let given { return given }
        return try await recognise(image)
    }

    /// An observation half as tall again as the usual line, or more, has read writing from several rows as one line, as happens with chords
    /// close above the words: the chords of the rows above and below are lost in it, and its words' boxes span rows. When its box
    /// holds two or more rows of ink with clear paper between them, it is read again one row at a time and the rows take its place.
    /// With no clear paper, a line of words gives up the upper part of its box, so the chords there are looked for again; a title,
    /// whose letters are wider than those of the page's other words, keeps its whole box.
    private static func rowByRow(_ lines: [Line], image: CGImage, ink: Ink) async throws -> [Line] {
        let heights = lines.map { $0.maxY - $0.minY }.sorted()
        let usual = heights[heights.count / 2]
        // Capitals and figures stand lower than words with their tails, so a line of words is measured against the others.
        let words = lines.filter(isWords)
        let wordHeights = words.map { $0.maxY - $0.minY }.sorted()
        let letterWidths = words.map(letterWidth).sorted()
        var out: [Line] = []
        var bands: [CGRect] = []
        for line in lines {
            let box = CGRect(x: line.minX, y: line.minY, width: line.maxX - line.minX, height: line.maxY - line.minY)
            let rows = box.height > usual * 1.5 ? ink.rows(in: box, least: usual * 0.4) : []
            if rows.count >= 2 {
                bands += rows
            } else if isWords(line), box.height > wordHeights[words.count / 2] * 1.5, letterWidth(line) < letterWidths[words.count / 2] * 1.25 {
                out.append(line.lowered(to: wordHeights[words.count / 2]))
            } else {
                out.append(line)
            }
        }
        let reads = try await recognise(bands.map { crop(image, $0, pad: Int($0.height)) })
        // A crop's margin takes in the rows above and below the band, which are read whole elsewhere.
        for (band, got) in zip(bands, reads) {
            for line in onPage(got, readIn: band) where band.minY...band.maxY ~= (line.minY + line.maxY) / 2 {
                if let new = withoutRepeats(line, over: out) { out.append(new) }
            }
        }
        return out
    }

    private static func letterWidth(_ line: Line) -> CGFloat { (line.maxX - line.minX) / CGFloat(max(1, line.text.count)) }

    /// Lines read again in a crop of `rect` with a margin of its height all round (`crop(image, rect, pad: Int(rect.height))`),
    /// moved back to page pixels and marked reread.
    private static func onPage(_ got: [Line], readIn rect: CGRect) -> [Line] {
        let dx = rect.minX - CGFloat(Int(rect.height))
        let dy = rect.minY - CGFloat(Int(rect.height))
        return got.map { read in
            var line = read
            line.letters = line.letters.map { Letter(char: $0.char, minX: $0.minX + dx, maxX: $0.maxX + dx, reread: true) }
            line.words = line.words.map { Word(text: $0.text, rect: $0.rect.offsetBy(dx: dx, dy: dy), reread: true) }
            line.minX += dx
            line.maxX += dx
            line.minY += dy
            line.maxY += dy
            return line
        }
    }

    /// A line read in a crop, without the words that lie over a word already read, or nil when none is left: the crop's margin takes in the
    /// marks beside its ink, whole or cut, and they are read there a second time.
    private static func withoutRepeats(_ line: Line, over known: [Line]) -> Line? {
        let read = known.flatMap(\.words).map(\.rect)
        let new = line.words.filter { word in
            !read.contains { other in
                // A box two rows tall lies over the words of the next row too, and has not read them.
                abs(other.midY - word.rect.midY) < min(other.height, word.rect.height) / 2
                    && other.intersection(word.rect).area > min(other.area, word.rect.area) / 2
            }
        }
        if new.count == line.words.count { return line }
        return new.isEmpty ? nil : Line(new.map { Word(text: $0.text, rect: $0.rect, reread: true) }, of: line)
    }

    /// A second look can read the same mark the first look read, its box having missed the ink a little; a reread single chord
    /// beside the same chord on the same row is that echo, not another chord.
    private static func droppingEchoes(_ lines: [Line]) -> [Line] {
        return lines.enumerated().filter { index, line in
            guard line.reread, line.words.count <= 1, line.text.count <= 6, SongSelectPDF.isChord(line.text) else { return true }
            let height = line.maxY - line.minY
            return !lines.enumerated().contains { otherIndex, other in
                otherIndex != index && (other.reread == false || other.text.contains(" ")) && other.text.split(separator: " ").contains(Substring(line.text))
                    && other.minX - line.maxX < height * 2 && line.minX - other.maxX < height * 2
                    && min(other.maxY, line.maxY) - max(other.minY, line.minY) > height * 0.5
            }
        }.map(\.element)
    }

    /// The page cut into six overlapping tiles, two across and three down, left to right and top to bottom. Each is read on its own,
    /// blown up to the reader's full size, so small and handwritten marks it passed over on the whole page are found.
    private static func tileRects(of image: CGImage) -> [CGRect] {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let columns = 2
        let rows = 3
        let overlap: CGFloat = 0.12
        var tiles: [CGRect] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let x0 = max(0, width * (CGFloat(column) / CGFloat(columns) - overlap / 2))
                let x1 = min(width, width * (CGFloat(column + 1) / CGFloat(columns) + overlap / 2))
                let y0 = max(0, height * (CGFloat(row) / CGFloat(rows) - overlap / 2))
                let y1 = min(height, height * (CGFloat(row + 1) / CGFloat(rows) + overlap / 2))
                tiles.append(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).integral)
            }
        }
        return tiles
    }

    /// What the tiles read that overlaps nothing already read, in page pixels. Tiles are taken in order and each kept line counts as
    /// read for the tiles after it, so where two tiles overlap the first one's reading is kept.
    private static func kept(_ reads: [[Line]], from tiles: [CGRect], known: [Line]) -> [Line] {
        var kept: [Line] = []
        var covered = known.flatMap(\.covered)
        for (tile, read) in zip(tiles, reads) {
            for var line in read {
                line.letters = line.letters.map { Letter(char: $0.char, minX: $0.minX + tile.minX, maxX: $0.maxX + tile.minX) }
                line.words = line.words.map { Word(text: $0.text, rect: $0.rect.offsetBy(dx: tile.minX, dy: tile.minY)) }
                line.minX += tile.minX
                line.maxX += tile.minX
                line.minY += tile.minY
                line.maxY += tile.minY
                // Kept only when no word of it sits on something already read.
                let mine = line.words.map(\.rect)
                let overlapping = mine.filter { word in covered.contains { $0.intersection(word).area > 0.3 * word.area } }.count
                guard !mine.isEmpty, overlapping == 0 else { continue }
                kept.append(line)
                covered += mine
            }
        }
        return kept
    }

    /// How many pictures are read at once in the whole app, however many pages and files are being read: enough to keep the phone's
    /// text reader busy, few enough that the readings under way do not all sit in memory together when a folder's files are read
    /// several at once.
    private static let turns = ReadingTurns(4)

    /// Each picture read, the results in the order given; a missing picture reads as nothing.
    static func recognise(_ images: [CGImage?]) async throws -> [[Line]] {
        try await withThrowingTaskGroup(of: (Int, [Line]).self) { group in
            for (index, image) in images.enumerated() {
                group.addTask {
                    guard let image else { return (index, []) }
                    return (index, try await recognise(image))
                }
            }
            var results = [[Line]](repeating: [], count: images.count)
            for try await (index, lines) in group { results[index] = lines }
            return results
        }
    }

    /// Lines with the box of each word. The text is read with the minimum text height lowered to nothing, so the small chords above the
    /// words are read too; the older request class reads fewer of them.
    private static func recognise(_ image: CGImage) async throws -> [Line] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false  // chord names and lyrics' own spellings are not words to correct
        request.automaticallyDetectsLanguage = false
        request.recognitionLanguages = [Locale.Language(identifier: "en-US")]
        request.minimumTextHeightFraction = 0
        await turns.take()
        let read: Result<[RecognizedTextObservation], any Error>
        do { read = .success(try await request.perform(on: image)) } catch { read = .failure(error) }
        await turns.give()
        let observations = try read.get()
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        return observations.compactMap { observation -> Line? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string
            var letters: [Letter] = []
            var words: [Word] = []
            var index = text.startIndex
            while index < text.endIndex {
                if text[index] == " " {
                    letters.append(Letter(char: " ", minX: -1, maxX: -1))
                    index = text.index(after: index)
                    continue
                }
                var end = index
                while end < text.endIndex, text[end] != " " { end = text.index(after: end) }
                let word = text[index..<end]
                // A letter's own box comes back as its word's or line's box; the word's is reliable, so its letters share it equally.
                if let box = candidate.boundingBox(for: index..<end)?.boundingBox.cgRect {
                    words.append(
                        Word(
                            text: String(word),
                            rect: CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height)))
                    let minX = box.minX * width
                    let step = box.width * width / CGFloat(word.count)
                    for (k, char) in word.enumerated() {
                        letters.append(Letter(char: char, minX: minX + step * CGFloat(k), maxX: minX + step * CGFloat(k + 1)))
                    }
                }
                index = end
            }
            let box = observation.boundingBox.cgRect  // normalised, origin bottom left
            return Line(
                text: text, letters: letters, minX: box.minX * width, maxX: box.maxX * width,
                minY: (1 - box.maxY) * height, maxY: (1 - box.minY) * height, confidence: candidate.confidence, words: words)
        }
    }

    /// Runs an async job to its end on the thread that asks; the reader is only ever called off the main thread or in tests. Vision
    /// needs a thread of Swift's shared pool to finish, so callers must never hold all of those at once.
    private static func blocking<T: Sendable>(_ job: @escaping @Sendable () async -> T) -> T {
        let box = Box<T>()
        let done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            box.value = await job()
            done.signal()
        }
        done.wait()
        return box.value!
    }

    private final class Box<T>: @unchecked Sendable { var value: T? }

    /// Turns to read a picture: `take` waits while every turn is out, and `give` hands one back to whoever has waited longest.
    private actor ReadingTurns {
        private var free: Int
        private var waiting: [CheckedContinuation<Void, Never>] = []

        init(_ count: Int) { free = count }

        func take() async {
            if free > 0 {
                free -= 1
                return
            }
            await withCheckedContinuation { waiting.append($0) }
        }

        func give() {
            if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
        }
    }

    private static func crop(_ image: CGImage, _ rect: CGRect, pad: Int) -> CGImage? {
        guard let piece = image.cropping(to: rect) else { return nil }
        let width = Int(rect.width) + 2 * pad
        let height = Int(rect.height) + 2 * pad
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(piece, in: CGRect(x: pad, y: pad, width: Int(rect.width), height: Int(rect.height)))
        return context.makeImage()
    }

    // MARK: Chart

    /// Runs, lines, columns and chord placement as the SongSelect PDF reader does them, on the recognised lines of every page.
    static func chart(pages: [(lines: [Line], size: CGSize)], previews: [CGImage], unread: [Int] = []) -> Reading? {
        var builder = SongSelectPDF.ChartBuilder()
        var reading = Reading(previews: previews, unreadPages: unread)
        for (pageIndex, page) in pages.enumerated() {
            guard page.size.width > 0 else { continue }
            let scale = 612 / page.size.width
            let pageHeight = page.size.height * scale
            let lines = exploded(withoutCornerLetter(page.lines)).map { repaired($0) }
            var runs = lines.flatMap { runs(of: $0, scale: scale, pageHeight: pageHeight) }
            runs.removeAll { isPageNumber($0.text) }
            guard !runs.isEmpty else { continue }
            let sizes = runs.map(\.size).sorted()
            let typical = sizes[sizes.count / 2]
            let rows = rows(of: runs)
            // The copyright lines at the foot run across the whole page and say nothing about its columns.
            let boundary = columnBoundary(runs.filter { !isFooterLine($0.text) }, gutter: typical / 2)
            // The sheet's heading: the rows from the top of the page up to the first that names a section or holds chords. On the first
            // page it holds the title and is read across the whole page; on a later page it repeats the title and is dropped.
            let heading = headingRowCount(rows, boundary: boundary, title: reading.title, firstPage: pageIndex == 0)
            var columns = [rows]
            if let boundary {
                columns = [Array(rows.prefix(heading))] + self.columns(Array(rows.dropFirst(heading)), boundary: boundary, gutter: typical / 2)
            }
            if pageIndex > 0 { columns[0] = boundary == nil ? Array(rows.dropFirst(heading)) : [] }  // a later page's heading repeats the title
            var started = pageIndex > 0  // the rows above the first section name or chord row are the sheet's heading
            for column in columns {
                var notes = OwedNotes()
                var inFooter = false  // from the copyright line to the foot of a column, nothing is the song's
                for row in column {
                    let size = row.first?.size ?? typical
                    let y = row.first?.minY ?? 0
                    for part in parts(of: row) {
                        switch part {
                        case .label(let name):
                            started = true
                            notes.settle(&builder)
                            builder.label(name)
                        case .chords(let tokens, let lead):
                            started = true
                            notes.settle(&builder)
                            builder.chords(tokens, size: size, y: y)
                            if let lead { builder.lyrics([SongSelectPDF.Glyph(text: lead, minX: 0, maxX: 0)], size: size, y: y) }
                        case .note(let text):
                            if started, !inFooter { notes.add(text, y: y) }
                        case .lyrics(let runs):
                            let text = SongSelectPDF.joined(runs).trimmingCharacters(in: CharacterSet(charactersIn: "[]J "))
                            if started, isFooterLine(text) { inFooter = true }
                            if let said = keyLine(text) {
                                reading.key = said
                            } else if !started {
                                // The top line of the sheet, before any chord or section name, is its title; the rest of the heading is dropped.
                                if reading.title == nil, pageIndex == 0, matches(text, #"\p{L}"#) { reading.title = text }
                            } else if !inFooter {
                                notes.settle(&builder, unlessOver: y, within: size * 2.4)
                                builder.lyrics(lyricGlyphs(runs), size: size, y: y)
                            }
                        }
                    }
                }
                notes.settle(&builder)
            }
        }
        reading.sections = builder.finish()
        guard reading.chordCount > 0 || !reading.sections.isEmpty else { return nil }
        // The builder marked each chord it wrote, so the marks follow the chart's chords in reading order; the count is a guard.
        reading.unsureChords = reading.chordCount == builder.chordsKept ? builder.unsureKept : []
        return reading
    }

    /// How many rows from the top of a page are its heading: lyric rows before the first row that names a section or holds chords, in
    /// either column. A heading row can carry the writers or the tempo far to its right, so it is not read as two columns. On a later
    /// page only its top row, when it is the title alone or with "(cont.)" or a page number, is a heading, so a page that starts in the middle of a verse keeps it.
    static func headingRowCount(_ rows: [[SongSelectPDF.Run]], boundary: CGFloat?, title: String?, firstPage: Bool) -> Int {
        func isBody(_ row: [SongSelectPDF.Run]) -> Bool {
            let parts = boundary.map { b in [row.filter { $0.minX < b }, row.filter { $0.minX >= b }] } ?? [row]
            return ([row] + parts).contains { half in
                PictureSheet.parts(of: half).contains { part in
                    switch part {
                    case .lyrics, .note: false
                    case .label, .chords: true
                    }
                }
            }
        }
        if firstPage { return rows.prefix { !isBody($0) }.count }
        func words(_ text: String) -> String {
            text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        }
        guard let top = rows.first, let title = title.map(words), !title.isEmpty else { return 0 }
        let row = words(SongSelectPDF.joined(top))
        guard row.hasPrefix(title) else { return 0 }
        let rest = row.dropFirst(title.count)
        return rest.range(of: #"^( (cont|continued|page))?( \d+)?$"#, options: .regularExpression) != nil ? 1 : 0
    }

    /// The sheet's footer: the copyright line, the CCLI number and SongSelect's licence line. The song's own words never start with these.
    static func isFooterLine(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        return lower.hasPrefix("©") || lower.hasPrefix("(c)") || lower.hasPrefix("copyright") || lower.contains("ccli")
            || lower.contains("for use solely with the songselect") || lower.contains("all rights reserved") || lower.contains("used by permission")
    }

    /// What a row is on the chart, with its text: a section name, a chord row or words. `trimmed` is true for a chord row whose marks
    /// that are no chord were left out.
    static func classified(_ row: [SongSelectPDF.Run]) -> (text: String, kind: SongSelectPDF.LineKind, trimmed: Bool) {
        let text = SongSelectPDF.joined(row).trimmingCharacters(in: CharacterSet(charactersIn: "[]J "))
        var kind = SongSelectPDF.classify(row, bodyHasBold: false)
        if case .label = kind { kind = .lyrics }
        // A section name read with a digit for a letter inside the word ("So1o 2", "Ch0rus") is still that section name.
        let named = text.replacingOccurrences(of: #"(?<=[A-Za-z])[1|](?=[A-Za-z])"#, with: "l", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=[A-Za-z])0(?=[A-Za-z])"#, with: "o", options: .regularExpression)
        if ChordsAboveWords.isLabel(named)
            || named.range(of: #"^(Solo|Outro|Intro|Bridge|Verse|Chorus|Tag|Ending|Interlude)\s*\d*$"#, options: [.regularExpression, .caseInsensitive]) != nil
        {
            kind = .label(SongSelectPDF.sectionTitle(named))
        }
        // Handwriting leaves a stray mark or two on a row of chords: a row that is mostly chords is a chord row, and
        // the marks that are no chord are left out.
        var trimmed = false
        if case .lyrics = kind {
            let tokens = SongSelectPDF.tokens(of: row)
            let chords = tokens.filter { SongSelectPDF.isChord($0.text) }
            if chords.count >= 2, chords.count * 10 >= tokens.count * 6 {
                kind = .chords(chords)
                trimmed = true
            }
        }
        // Brackets, dots and the like name nothing on a row of chords; a bar line, a beat and a dash do.
        if case .chords(let tokens) = kind { kind = .chords(tokens.filter { matches($0.text, #"[\p{L}\p{N}|/%-]"#) }) }
        return (text, kind, trimmed)
    }

    /// The page's lines without a letter printed large in a corner, such as the key: a lone chord name more than twice as tall as the
    /// usual line, above every other chord of the page. Beside the title it would make the heading a row of chords, which cuts the title
    /// from its row and puts a chord that is not on the sheet at the top of a column. Large chords further down stay: handwritten chords
    /// can be taller than the print they stand over.
    private static func withoutCornerLetter(_ lines: [Line]) -> [Line] {
        let heights = lines.map { $0.maxY - $0.minY }.sorted()
        let chords = lines.indices.filter { lines[$0].text.split(separator: " ").allSatisfy { SongSelectPDF.isChord(String($0)) } }
            .sorted { lines[$0].minY < lines[$1].minY }
        guard chords.count >= 2 else { return lines }
        let usual = heights[heights.count / 2]
        let top = lines[chords[0]]
        guard SongSelectPDF.isChord(top.text), top.maxY - top.minY > usual * 2, top.maxY <= lines[chords[1]].minY else { return lines }
        var kept = lines
        kept.remove(at: chords[0])
        return kept
    }

    /// An observation about twice as tall as the usual line holds two lines of writing, such as chords written above the words;
    /// it becomes one line per word so each word goes to the line its own box sits on.
    static func exploded(_ lines: [Line]) -> [Line] {
        let heights = lines.map { $0.maxY - $0.minY }.sorted()
        guard !heights.isEmpty else { return lines }
        let usual = heights[heights.count / 2]
        return lines.flatMap { line -> [Line] in
            guard line.maxY - line.minY > usual * 1.4, line.words.count > 1 else { return [line] }
            // Two lines of writing put their words on two rows. Words that share one row are one line of tall writing, such as
            // words with descenders read beside chords that have none: they stay one line.
            let middles = line.words.map(\.rect.midY)
            guard let top = middles.min(), let bottom = middles.max(), bottom - top > usual * 0.5 else { return [line] }
            return line.words.map { word in
                var piece = Line(
                    text: word.text, letters: [], minX: word.rect.minX, maxX: word.rect.maxX, minY: word.rect.minY, maxY: word.rect.maxY,
                    confidence: line.confidence)
                let step = word.rect.width / CGFloat(word.text.count)
                piece.letters = word.text.enumerated().map {
                    Letter(char: $1, minX: word.rect.minX + step * CGFloat($0), maxX: word.rect.minX + step * CGFloat($0 + 1), reread: word.reread)
                }
                piece.words = [word]
                return piece
            }
        }
    }

    /// A row's letters as one lyric line, with a space between its runs. On a picture every run starts a new word: a line is cut
    /// into runs only at a gap wider than a letter, and a tall observation into its words. The boxes of the words of a tall
    /// observation nearly touch, so the gap the PDF reader looks for between words is not there and the space is put back here.
    /// A PDF's runs can be syllables of one word under their chords, so the PDF reader keeps runs that touch together.
    private static func lyricGlyphs(_ row: [SongSelectPDF.Run]) -> [SongSelectPDF.Glyph] {
        var out: [SongSelectPDF.Glyph] = []
        for glyph in SongSelectPDF.mergedGlyphs(row) {
            if glyph.startsRun, let last = out.last, !last.isWhitespace {
                out.append(SongSelectPDF.Glyph(text: " ", minX: last.maxX, maxX: max(last.maxX, glyph.minX)))
            }
            out.append(glyph)
        }
        return out
    }

    /// "Key - C", "Key of G" or "Key: Am" on a line of its own.
    private static func keyLine(_ text: String) -> String? {
        guard let match = text.range(of: #"^(?i:key)\s*(?:of|[-:–])?\s*([A-G][#b♯♭]?m?)\s*$"#, options: .regularExpression) else { return nil }
        return text[match].range(of: #"[A-G][#b♯♭]?m?\s*$"#, options: .regularExpression).map { String(text[$0]).trimmingCharacters(in: .whitespaces) }
    }

    private static func isPageNumber(_ text: String) -> Bool {
        text.range(of: #"^(?i:page)\s*\d+(\s*(/|of)\s*\d+)?$"#, options: .regularExpression) != nil
    }

    /// A recognised line is cut into runs where the gap between its letters is wider than this many times the line's height.
    private static let runGap: CGFloat = 1.2

    /// One recognised line as runs: split where the gap between letters is wider than a letter or so, so a chord row of
    /// "G/B      C" is two runs at their own places, as a PDF draws them. Points of a 612-wide page, y up.
    private static func runs(of line: Line, scale: CGFloat, pageHeight: CGFloat) -> [SongSelectPDF.Run] {
        // A space has no box of its own: it sits between the letters around it.
        var points: [(char: String, minX: CGFloat, maxX: CGFloat, reread: Bool)] = []
        for (i, letter) in line.letters.enumerated() {
            if letter.char == " " {
                let left = points.last?.maxX ?? line.minX * scale
                let right = line.letters[(i + 1)...].first { $0.char != " " }.map { $0.minX * scale } ?? left
                points.append((" ", left, max(left, right), false))
            } else {
                points.append((String(letter.char), letter.minX * scale, letter.maxX * scale, letter.reread))
            }
        }
        let size = (line.maxY - line.minY) * scale
        var label = line.text.trimmingCharacters(in: .whitespaces)
        // "[Chorus]"; a bracket can read as J
        if label.hasPrefix("["), label.hasSuffix("]") || label.hasSuffix("J") { label = String(label.dropFirst().dropLast()) }
        let minY = pageHeight - line.maxY * scale
        // The reader says how sure it was of a line, not of each word.
        let isUnsureLine = line.confidence < 0.5
        var out: [SongSelectPDF.Run] = []
        var current: [SongSelectPDF.Glyph] = []
        func flush() {
            let ink = current.filter { !$0.isWhitespace }
            guard let first = ink.first, let last = ink.last else {
                current = []
                return
            }
            var text = current.map(\.text).joined().trimmingCharacters(in: .whitespaces)
            if label != line.text.trimmingCharacters(in: .whitespaces), out.isEmpty { text = label }
            let run = SongSelectPDF.Run(
                text: text, glyphs: Array(current.drop(while: \.isWhitespace)), minX: first.minX, maxX: last.maxX, minY: minY, fontName: "", size: size)
            out.append(run)
            current = []
        }
        var lastInk: CGFloat?
        for point in points {
            let isSpace = point.char == " "
            if !isSpace, let lastInk, point.minX - lastInk > size * runGap { flush() }
            current.append(
                SongSelectPDF.Glyph(
                    text: point.char, minX: point.minX, maxX: point.maxX, startsRun: current.isEmpty, isUnsure: isUnsureLine || point.reread))
            if !isSpace { lastInk = point.maxX }
        }
        flush()
        return out
    }

    /// A picture's rows wobble: runs share a row when their middles are closer than half the smaller of their heights, so a line of
    /// small handwritten chords above printed words stays its own row. Runs of one row stand beside each other, so a run over or under one
    /// of a row's runs is on a row of its own however close they are. Top row first, left to right.
    static func rows(of runs: [SongSelectPDF.Run]) -> [[SongSelectPDF.Run]] {
        let middle = { (run: SongSelectPDF.Run) in run.minY + run.size / 2 }
        let isOver = { (a: SongSelectPDF.Run, b: SongSelectPDF.Run) in
            min(a.maxX, b.maxX) - max(a.minX, b.minX) > min(a.maxX - a.minX, b.maxX - b.minX) / 2
        }
        var rows: [[SongSelectPDF.Run]] = []
        for run in runs.sorted(by: { middle($0) > middle($1) }) {
            if let last = rows.last, let first = last.first, abs(middle(first) - middle(run)) < min(first.size, run.size) * 0.5,
                !last.contains(where: { isOver($0, run) })
            {
                rows[rows.count - 1].append(run)
            } else {
                rows.append([run])
            }
        }
        return rows.map { $0.sorted { $0.minX < $1.minX } }
    }

    /// Two columns: a gap down the middle of the page that few runs cross, with several runs starting just right of it. The gap is
    /// at least `gutter` wide: the spaces between the words of a typed sheet line up down the page, but the reader's word boxes
    /// leave a point or two between words. The gutter is half a line's height, not a whole one: a handwritten sheet's lines are
    /// tall and its columns can sit closer than a line is tall.
    /// How many may cross goes by how many start there: on a sheet of two columns the title, a chord row written past the gap and a
    /// long handwritten line reach across it, against a whole column of starts. On a sheet of one column the chords that line up there
    /// stand over words that cross it, about one crossing for each start.
    private static func columnBoundary(_ runs: [SongSelectPDF.Run], gutter: CGFloat) -> CGFloat? {
        // A run that starts a little left of the gap and goes on to its right is the right column's: a hand is less even than print.
        let crossing = { (x: CGFloat) in
            runs.filter { $0.minX < x - 2 && $0.maxX > x - gutter && x - $0.minX > ($0.maxX - $0.minX) * 0.3 }.count
        }
        var best: (x: CGFloat, starting: Int, crossing: Int)?
        var x: CGFloat = 612 * 0.4
        while x < 612 * 0.62 {
            let crossing = crossing(x)
            let starting = runs.filter { $0.minX >= x && $0.minX < x + 25 }.count
            if starting >= 4, crossing <= max(1, starting / 5), best.map({ (starting, -crossing) > ($0.starting, -$0.crossing) }) ?? true {
                best = (x, starting, crossing)
            }
            x += 2
        }
        // The most starts lie at the print's edge; the gap itself is where the fewest runs cross, up to 25 points further left.
        return best.map { best in stride(from: best.x, to: best.x - 25, by: -2).min { crossing($0) < crossing($1) } ?? best.x }
    }
}

// MARK: Ink

extension CGRect { fileprivate var area: CGFloat { isNull ? 0 : width * height } }

/// The dark marks of a page, for finding what the first look left unread.
struct Ink {
    let width: Int, height: Int
    var dark: [Bool]

    init(_ image: CGImage) {
        let width = image.width
        let height = image.height
        self.width = width
        self.height = height
        var pixels = [UInt8](repeating: 255, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
            else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        // The paper is the lighter quarter of the page; ink is anything well below it.
        var histogram = [Int](repeating: 0, count: 256)
        for p in pixels { histogram[Int(p)] += 1 }
        var seen = 0
        var paper = 255
        for level in 0..<256 {
            seen += histogram[level]
            if seen * 4 >= pixels.count * 3 {
                paper = level
                break
            }
        }
        dark = pixels.map { Int($0) < paper - 70 }
    }

    /// Whether any ink stands in this part of the page.
    func isDark(in part: CGRect) -> Bool {
        let part = part.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !part.isEmpty else { return false }
        return (Int(part.minY)..<Int(part.maxY)).contains { y in dark[(y * width + Int(part.minX))..<(y * width + Int(part.maxX))].contains(true) }
    }

    /// Clusters of ink the recognised boxes do not cover: connected marks, joined when close on one row.
    func unreadClusters(covered: [CGRect]) -> [CGRect] {
        var mask = dark
        for r in covered {
            let x0 = max(0, Int(r.minX) - 4)
            let x1 = min(width - 1, Int(r.maxX) + 4)
            let y0 = max(0, Int(r.minY) - 4)
            let y1 = min(height - 1, Int(r.maxY) + 4)
            if x0 > x1 || y0 > y1 { continue }
            for y in y0...y1 { for x in x0...x1 { mask[y * width + x] = false } }
        }
        var seen = [Bool](repeating: false, count: width * height)
        var boxes: [CGRect] = []
        for start in 0..<(width * height) where mask[start] && !seen[start] {
            var stack = [start]
            seen[start] = true
            var minX = width
            var maxX = 0
            var minY = height
            var maxY = 0
            var count = 0
            while let p = stack.popLast() {
                let x = p % width
                let y = p / width
                count += 1
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
                for dy in -1...1 {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx
                        let ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let q = ny * width + nx
                        if mask[q] && !seen[q] {
                            seen[q] = true
                            stack.append(q)
                        }
                    }
                }
            }
            if count >= 12 { boxes.append(CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)) }
        }
        boxes.sort { $0.minX < $1.minX }
        var clusters: [CGRect] = []
        for b in boxes {
            if let i = clusters.firstIndex(where: { c in
                let overlap = min(c.maxY, b.maxY) - max(c.minY, b.minY)
                return overlap > 0.3 * min(c.height, b.height) && b.minX - c.maxX < 0.6 * max(c.height, b.height) && b.minX >= c.minX
            }) {
                clusters[i] = clusters[i].union(b)
            } else {
                clusters.append(b)
            }
        }
        return clusters.filter { $0.height >= 12 && $0.height < 200 && $0.width < 600 }
    }

    /// The rows of writing inside a box: bands of pixel rows that hold ink, split where a row holds none, each at least `least`
    /// pixels tall, as wide as the box. The box is widened by `least` up and down so the ink of its top and bottom rows is whole.
    func rows(in box: CGRect, least: CGFloat) -> [CGRect] {
        let x0 = max(0, Int(box.minX))
        let x1 = min(width - 1, Int(box.maxX))
        let y0 = max(0, Int(box.minY - least))
        let y1 = min(height - 1, Int(box.maxY + least))
        guard x0 < x1, y0 < y1 else { return [] }
        var bands: [CGRect] = []
        var start: Int?
        for y in y0...y1 {
            let inked = (x0...x1).contains { dark[y * width + $0] }
            if inked, start == nil { start = y }
            if !inked || y == y1, let top = start {
                let bottom = inked ? y : y - 1
                if CGFloat(bottom - top + 1) >= least { bands.append(CGRect(x: x0, y: top, width: x1 - x0 + 1, height: bottom - top + 1)) }
                start = nil
            }
        }
        // A band cut at the widened edge is a neighbouring row's ink, not this box's.
        return bands.filter { $0.minY > CGFloat(y0) && $0.maxY < CGFloat(y1 + 1) }
    }

    /// Coverage of a box on a 16 by 20 grid, to compare marks by shape.
    private func shape(_ r: CGRect) -> [Float] {
        var grid = [Float](repeating: 0, count: 16 * 20)
        for gy in 0..<20 {
            for gx in 0..<16 {
                let x0 = Int(r.minX + r.width * CGFloat(gx) / 16)
                let x1 = max(x0 + 1, Int(r.minX + r.width * CGFloat(gx + 1) / 16))
                let y0 = Int(r.minY + r.height * CGFloat(gy) / 20)
                let y1 = max(y0 + 1, Int(r.minY + r.height * CGFloat(gy + 1) / 20))
                var on = 0
                var all = 0
                for y in max(0, y0)..<min(y1, height) {
                    for x in max(0, x0)..<min(x1, width) {
                        all += 1
                        if dark[y * width + x] { on += 1 }
                    }
                }
                grid[gy * 16 + gx] = all == 0 ? 0 : Float(on) / Float(all)
            }
        }
        return grid
    }

    /// A box shrunk to the ink inside it.
    private func tight(_ r: CGRect) -> CGRect {
        var minX = Int.max
        var maxX = -1
        var minY = Int.max
        var maxY = -1
        for y in max(0, Int(r.minY))..<min(height, Int(r.maxY)) {
            for x in max(0, Int(r.minX))..<min(width, Int(r.maxX)) where dark[y * width + x] {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        return maxX < 0 ? r : CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// A lone mark the reader could not name is a chord letter when its shape is clearly closer to one chord letter read on this
    /// page than to every other; otherwise it stays unread and is never guessed.
    func matchLoneMarks(lines: [PictureSheet.Line]) -> [PictureSheet.Line] {
        var references: [(letter: String, shape: [Float])] = []
        for line in lines where line.text.count <= 3 {
            for token in line.text.split(separator: " ") where token.count == 1 && "ABCDEFG".contains(token) {
                guard let letter = line.letters.first(where: { String($0.char) == token }) else { continue }
                let r = tight(CGRect(x: letter.minX - 2, y: line.minY - 2, width: letter.maxX - letter.minX + 4, height: line.maxY - line.minY + 4))
                references.append((String(token), shape(r)))
            }
        }
        guard !references.isEmpty else { return [] }
        var found: [PictureSheet.Line] = []
        for r in unreadClusters(covered: lines.flatMap(\.covered)) where r.width < r.height * 1.2 && !drawing(of: whole(r)).hasRaised {
            let mine = shape(r)
            var best: [String: Float] = [:]
            for ref in references {
                let d = zip(mine, ref.shape).reduce(Float(0)) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
                best[ref.letter] = min(best[ref.letter] ?? .infinity, d)
            }
            let order = best.sorted { $0.value < $1.value }
            let clear = order.count >= 2 ? order[0].value * 2 < order[1].value : order[0].value < 15
            guard clear, let letter = order.first?.key else { continue }
            found.append(
                PictureSheet.Line(
                    text: letter, letters: [.init(char: Character(letter), minX: r.minX, maxX: r.maxX, reread: true)],
                    minX: r.minX, maxX: r.maxX, minY: r.minY, maxY: r.maxY, confidence: 0.5))
        }
        return found
    }
}
