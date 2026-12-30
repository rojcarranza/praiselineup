import ChordKit
import Compression
import Foundation

/// A vector drawing in Windows' own formats, EMF (with or without EMF+) and WMF, which Word and RTF files keep between their words and which the
/// system cannot draw. The drawing is a list of records; this reads the ones that write text or place a picture, so a drawing whose chords the
/// text lacks is found. Writing drawn as outlines has no text to find and counts as a drawing without chords.
/// The records are those of Microsoft's published formats: [MS-EMF], [MS-EMFPLUS] and [MS-WMF].
struct WindowsDrawing {
    /// Text as one record writes it, in the drawing's own units, y downward.
    struct Piece {
        var text: String
        var x: Double
        var y: Double
        var width: Double
        var height: Double
    }

    /// The drawing's text. A drawing in both EMF+ and EMF says everything twice, each in units of its own, so the two are read apart.
    private(set) var writings: [[Piece]] = [[], []]
    /// The pictures placed in the drawing, as files.
    private(set) var pictures: [Data] = []
    /// Lines and shapes drawn: the grid of one chord diagram alone has ten.
    private(set) var strokes = 0
    /// Whether the drawing stops before its end, or writes text by the numbers of a font's own signs, which say no letters.
    private(set) var isUnreadable = false

    /// Nil when the data is no such drawing.
    init?(_ data: Data) {
        let file = Records(Self.unzipped(data))
        if file.u32(0) == 1, file.u32(40) == 0x464D_4520 {
            readEMF(file)
        } else {
            // A WMF file starts with a header of its own, which an RTF file leaves out.
            let start = file.u32(0) == 0x9AC6_CDD7 ? 22 : 0
            guard [1, 2].contains(file.u16(start)), file.u16(start + 2) == 9, [0x100, 0x300].contains(file.u16(start + 4)) else { return nil }
            readWMF(file, from: start + 18)
        }
    }

    // MARK: Chords

    /// Whether the writing has chords a chart would lose, or cannot be read to tell. Chord names alone over a grid are chord diagrams, and one lone
    /// letter, such as a logo's, is no chord.
    var holdsChords: Bool { isUnreadable || writings.contains { holdsChords(Self.lines(of: $0)) } }

    private func holdsChords(_ lines: [String]) -> Bool {
        let rows = lines.map { line -> (chords: [String], hasWords: Bool, isMarked: Bool) in
            let bracketed = ChordPro.parseLine(line).compactMap(\.chord).filter(ChordsAboveWords.isChord)
            if !bracketed.isEmpty { return (bracketed, true, true) }
            var words = line.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.contains { $0.isLetter || $0.isNumber } }
            // "Intro: G C D"
            let isLabelled = line.firstIndex(of: ":").map { ChordsAboveWords.isLabel(String(line[...$0])) } ?? false
            if isLabelled, let colon = words.firstIndex(where: { $0.hasSuffix(":") }) { words.removeFirst(colon + 1) }
            let chords = words.filter { ChordsAboveWords.isChord($0) }
            return chords.count == words.count ? (chords, false, isLabelled && !chords.isEmpty) : ([], true, false)
        }
        let chords = rows.flatMap(\.chords)
        guard chords.count > 1 || chords.contains(where: { $0.count > 1 }) else { return false }
        return rows.indices.contains { index in
            let row = rows[index]
            guard !row.chords.isEmpty else { return false }
            return row.isMarked || rows.indices.contains(index + 1) && rows[index + 1].hasWords
                || strokes < Self.fewestStrokesOfADiagram && (row.chords.count > 2 || row.chords.contains { $0.count > 1 })
        }
    }

    private static let fewestStrokesOfADiagram = 10

    /// The pieces as lines of text, from the top and from the left. A program can write each letter on its own, so what stands close is one word.
    private static func lines(of pieces: [Piece]) -> [String] {
        var lines: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.y < $1.y }) {
            if let last = lines.last?.last, piece.y - last.y < min(piece.height, last.height) / 2 {
                lines[lines.count - 1].append(piece)
            } else {
                lines.append([piece])
            }
        }
        return lines.map { line in
            var text = ""
            var end = -Double.infinity
            for piece in line.sorted(by: { $0.x < $1.x }) {
                if !text.isEmpty, piece.x - end > piece.height * 0.15 { text += " " }
                text += piece.text
                end = piece.x + piece.width
            }
            return text
        }
    }

    // MARK: EMF

    /// How a drawing's own units stand on its page: only the move, the turn and the scale matter here, for text placed run by run.
    private struct Matrix {
        var m11 = 1.0, m12 = 0.0, m21 = 0.0, m22 = 1.0, dx = 0.0, dy = 0.0

        func place(_ x: Double, _ y: Double) -> (x: Double, y: Double) { (x * m11 + y * m21 + dx, x * m12 + y * m22 + dy) }

        func then(_ b: Matrix) -> Matrix {
            let origin = b.place(dx, dy)
            return Matrix(
                m11: m11 * b.m11 + m12 * b.m21, m12: m11 * b.m12 + m12 * b.m22, m21: m21 * b.m11 + m22 * b.m21, m22: m21 * b.m12 + m22 * b.m22,
                dx: origin.x, dy: origin.y)
        }
    }

    private struct Pen {
        var matrix = Matrix()
        var height = 12.0
        var x = 0.0
        var y = 0.0
        /// Text goes on from where the last ended, and its own place is ignored.
        var goesOn = false
    }

    private mutating func readEMF(_ file: Records) {
        var pen = Pen()
        var saved: [Pen] = []
        var fonts: [Int: Double] = [:]
        var plus = Matrix()
        var at = 0
        while true {
            let kind = file.u32(at)
            let size = file.u32(at + 4)
            guard size >= 8, at + size <= file.count else {
                isUnreadable = true
                return
            }
            let record = file.part(at, size)
            switch kind {
            case 14: return
            case 22: pen.goesOn = record.u32(8) & 1 != 0
            case 27: (pen.x, pen.y) = (Double(record.i32(8)), Double(record.i32(12)))
            case 33: saved.append(pen)
            case 34:
                // The state is named by how many saves back it is, -1 for the last.
                let back = -record.i32(8)
                if back > 0, back <= saved.count {
                    pen = saved[saved.count - back]
                    saved.removeLast(back)
                }
            case 35: pen.matrix = record.matrix(8)
            case 36:
                switch record.u32(32) {
                case 1: pen.matrix = Matrix()
                case 2: pen.matrix = record.matrix(8).then(pen.matrix)
                case 3: pen.matrix = pen.matrix.then(record.matrix(8))
                default: pen.matrix = record.matrix(8)
                }
            case 37: if let height = fonts[record.u32(8)] { pen.height = height }
            case 82: fonts[record.u32(8)] = Double(abs(record.i32(12)))
            case 83, 84: writeEMF(record, text: 36, isWide: kind == 84, with: &pen)
            case 96, 97:
                for index in 0..<min(record.u32(36), size / 40) { writeEMF(record, text: 40 + 40 * index, isWide: kind == 97, with: &pen) }
            case 108: writeSmall(record, with: &pen)
            case 70: readEMFPlus(record, in: &plus)
            case 80, 81: place(record, header: 48)
            case 76, 77, 114, 116: place(record, header: 84)
            // Lines and shapes, straight, round and freehand.
            case 2...8, 41...47, 54, 55, 85...92: strokes += 1
            default: break
            }
            at += size
        }
    }

    /// The text a record describes at `text`: its place, its letters and how far apart they stand.
    private mutating func writeEMF(_ record: Records, text: Int, isWide: Bool, with pen: inout Pen) {
        let count = record.u32(text + 8)
        let options = record.u32(text + 16)
        let start = record.u32(text + 12)
        guard count > 0 else { return }
        guard count <= record.count, start + count * (isWide ? 2 : 1) <= record.count, options & 0x10 == 0 else {
            isUnreadable = true
            return
        }
        // Each letter's step, or its step across and down.
        let step = options & 0x2000 == 0 ? 4 : 8
        let steps = record.u32(text + 36)
        let isSpaced = steps > 0 && steps + count * step <= record.count
        let width = isSpaced ? (0..<count).reduce(0.0) { $0 + Double(record.i32(steps + $1 * step)) } : Double(count) * pen.height / 2
        write(
            isWide ? record.wide(start, count) : record.narrow(start, count), x: Double(record.i32(text)), y: Double(record.i32(text + 4)), width: width,
            with: &pen)
    }

    private mutating func writeSmall(_ record: Records, with pen: inout Pen) {
        let count = record.u32(16)
        let options = record.u32(20)
        // Without a box around the text its letters follow at once; one flag says each takes a byte.
        let start = options & 0x100 == 0 ? 52 : 36
        let isWide = options & 0x200 == 0
        guard count > 0 else { return }
        guard count <= record.count, start + count * (isWide ? 2 : 1) <= record.count, options & 0x10 == 0 else {
            isUnreadable = true
            return
        }
        write(
            isWide ? record.wide(start, count) : record.narrow(start, count), x: Double(record.i32(8)), y: Double(record.i32(12)),
            width: Double(count) * pen.height / 2, with: &pen)
    }

    private mutating func write(_ text: String, x: Double, y: Double, width: Double, with pen: inout Pen, plus: Bool = false) {
        let place = pen.matrix.place(pen.goesOn ? pen.x : x, pen.goesOn ? pen.y : y)
        if pen.goesOn { pen.x += width }
        let across = abs(pen.matrix.m11) + abs(pen.matrix.m12)
        let down = abs(pen.matrix.m22) + abs(pen.matrix.m21)
        writings[plus ? 1 : 0].append(Piece(text: text, x: place.x, y: place.y, width: width * across, height: max(pen.height * down, 1)))
    }

    // MARK: EMF+

    /// The records a comment of an EMF holds when the drawing is in the newer format.
    private mutating func readEMFPlus(_ comment: Records, in matrix: inout Matrix) {
        guard comment.u32(12) == 0x2B46_4D45 else { return }
        var at = 16
        let end = min(12 + comment.u32(8), comment.count)
        while at + 12 <= end {
            let kind = comment.u16(at)
            let flags = comment.u16(at + 2)
            let size = comment.u32(at + 4)
            guard size >= 12, at + size <= end else {
                isUnreadable = true
                return
            }
            let record = comment.part(at, size)
            var pen = Pen(matrix: matrix)
            switch kind {
            case 0x402A: matrix = record.matrix(12)
            case 0x402B: matrix = Matrix()
            case 0x402C: matrix = flags & 0x2000 == 0 ? record.matrix(12).then(matrix) : matrix.then(record.matrix(12))
            case 0x402D:
                let move = Matrix(dx: record.float(12), dy: record.float(16))
                matrix = flags & 0x2000 == 0 ? move.then(matrix) : matrix.then(move)
            case 0x401C:
                let count = record.u32(20)
                guard count <= size, 40 + count * 2 <= size else {
                    isUnreadable = true
                    return
                }
                // The text stands in a box, and the font's own size is kept with the font: the box of a line is about as high.
                let height = record.float(36)
                pen.height = height > 0 ? min(height, 40) : 12
                write(record.wide(40, count), x: record.float(24), y: record.float(28), width: Double(count) * pen.height / 2, with: &pen, plus: true)
            case 0x4036:
                let count = record.u32(24)
                guard count <= size, 28 + count * 10 <= size, record.u32(16) & 1 != 0 else {
                    isUnreadable = true
                    return
                }
                // Each letter has a place of its own.
                for index in 0..<count {
                    let place = 28 + count * 2 + index * 8
                    write(record.wide(28 + index * 2, 1), x: record.float(place), y: record.float(place + 4), width: 7, with: &pen, plus: true)
                }
            // A bitmap, whose 40th byte ends the number that says whether it is a picture file.
            case 0x4008 where flags & 0x7F00 == 0x500 && (size < 20 || record.u32(16) == 1):
                guard size > 40 else {
                    isUnreadable = true
                    return
                }
                if record.u32(36) == 1 { pictures.append(record.data(40, size - 40)) }
            case 0x400A...0x4019: strokes += 1
            default: break
            }
            at += size
        }
    }

    // MARK: WMF

    private mutating func readWMF(_ file: Records, from start: Int) {
        var pen = Pen()
        var saved: [Pen] = []
        // The drawing's pens, brushes and fonts are named by the first free place in one list.
        var objects: [Double??] = []
        func add(_ height: Double?) {
            if let free = objects.firstIndex(where: { $0 == nil }) { objects[free] = .some(height) } else { objects.append(.some(height)) }
        }
        var at = start
        while true {
            let size = file.u32(at) * 2
            guard size >= 6, at + size <= file.count else {
                isUnreadable = true
                return
            }
            let record = file.part(at, size)
            switch record.u16(4) {
            case 0: return
            case 0x012E: pen.goesOn = record.u16(6) & 1 != 0
            case 0x0214: (pen.y, pen.x) = (Double(record.i16(6)), Double(record.i16(8)))
            case 0x001E: saved.append(pen)
            case 0x0127:
                let back = -record.i16(6)
                if back > 0, back <= saved.count {
                    pen = saved[saved.count - back]
                    saved.removeLast(back)
                }
            case 0x02FB: add(Double(abs(record.i16(6))))
            case 0x02FA, 0x02FC, 0x00F7, 0x01F9, 0x0142, 0x06FF: add(nil)
            case 0x01F0:
                let index = record.u16(6)
                if objects.indices.contains(index) { objects[index] = nil }
            case 0x012D:
                let index = record.u16(6)
                if objects.indices.contains(index), let height = objects[index] ?? nil { pen.height = height }
            case 0x0521:
                let count = record.u16(6)
                let place = 8 + count + count % 2
                guard place + 4 <= size else {
                    isUnreadable = true
                    return
                }
                write(
                    record.narrow(8, count), x: Double(record.i16(place + 2)), y: Double(record.i16(place)), width: Double(count) * pen.height / 2, with: &pen)
            case 0x0A32:
                let count = record.u16(10)
                let options = record.u16(12)
                // A box around the text or a clip to one stands before the letters.
                let start = options & 6 == 0 ? 14 : 22
                let steps = start + count + count % 2
                guard count > 0 else { break }
                guard start + count <= size, options & 0x10 == 0 else {
                    isUnreadable = true
                    return
                }
                let isSpaced = steps + count * 2 <= size
                write(
                    record.narrow(start, count), x: Double(record.i16(8)), y: Double(record.i16(6)),
                    width: isSpaced ? (0..<count).reduce(0.0) { $0 + Double(record.i16(steps + $1 * 2)) } : Double(count) * pen.height / 2, with: &pen)
            case 0x0F43: placePacked(record, at: 28)
            case 0x0B41: placePacked(record, at: 26)
            case 0x0940: placePacked(record, at: 22)
            case 0x0D33: placePacked(record, at: 24)
            case 0x0213, 0x0324, 0x0325, 0x0418, 0x041B, 0x0538, 0x061C, 0x0817, 0x081A, 0x0830: strokes += 1
            default: break
            }
            at += size
        }
    }

    // MARK: Pictures in the drawing

    /// A picture whose header and pixels a record keeps in two places, named one after the other at `header`.
    private mutating func place(_ record: Records, header: Int) {
        let (info, infoSize, bits, bitsSize) = (record.u32(header), record.u32(header + 4), record.u32(header + 8), record.u32(header + 12))
        guard infoSize > 0, bitsSize > 0 else { return }
        guard info + infoSize <= record.count, bits + bitsSize <= record.count else {
            isUnreadable = true
            return
        }
        addPicture(info: record.part(info, infoSize), bits: record.data(bits, bitsSize))
    }

    /// A picture whose pixels follow its header.
    private mutating func placePacked(_ record: Records, at start: Int) {
        guard start + 40 <= record.count else { return }
        let depth = record.u16(start + 14)
        let used = record.u32(start + 32)
        let colors = used > 0 ? used : depth <= 8 ? 1 << depth : 0
        let masks = record.u32(start) == 40 && record.u32(start + 16) == 3 ? 12 : 0
        let header = record.u32(start) + masks + colors * 4
        guard start + header < record.count else {
            isUnreadable = true
            return
        }
        addPicture(info: record.part(start, header), bits: record.data(start + header, record.count - start - header))
    }

    private mutating func addPicture(info: Records, bits: Data) {
        // The pixels can be a JPEG or a PNG file themselves; otherwise the two make a BMP file once its own first 14 bytes are put before them.
        if [4, 5].contains(info.u32(16)) { return pictures.append(bits) }
        func le(_ value: Int) -> Data { Data((0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
        pictures.append(Data("BM".utf8) + le(14 + info.count + bits.count) + le(0) + le(14 + info.count) + info.data(0, info.count) + bits)
    }

    // MARK: The file

    /// Word keeps some drawings gzipped (.emz and .wmz). One that cannot be unzipped whole comes back as it is.
    private static func unzipped(_ data: Data) -> Data {
        let file = Records(data)
        guard file.u16(0) == 0x8B1F, file.u16(2) & 0xFF == 8, data.count > 18 else { return data }
        let flags = file.u16(2) >> 8
        var at = 10
        if flags & 4 != 0 { at += 2 + file.u16(at) }
        // The file's name and a remark, each up to a zero.
        for flag in [8, 16] where flags & flag != 0 {
            while at < data.count, file.u16(at) & 0xFF != 0 { at += 1 }
            at += 1
        }
        if flags & 2 != 0 { at += 2 }
        let size = file.u32(data.count - 4)
        guard at < data.count - 8, (1...largestDrawing).contains(size) else { return data }
        let packed = [UInt8](file.data(at, data.count - 8 - at))
        var out = [UInt8](repeating: 0, count: size)
        return compression_decode_buffer(&out, size, packed, packed.count, nil, COMPRESSION_ZLIB) == size ? Data(out) : data
    }

    /// The room is taken before the drawing is read, and a file can claim any size.
    private static let largestDrawing = 200_000_000

    /// Numbers of a file, the smallest byte first. One past the end reads as 0.
    private struct Records {
        private let bytes: ArraySlice<UInt8>
        var count: Int { bytes.count }

        init(_ data: Data) { bytes = [UInt8](data)[...] }
        private init(bytes: ArraySlice<UInt8>) { self.bytes = bytes }

        func part(_ at: Int, _ size: Int) -> Records { Records(bytes: bytes[(bytes.startIndex + at)..<(bytes.startIndex + at + size)]) }
        func data(_ at: Int, _ size: Int) -> Data { Data(part(at, size).bytes) }
        func u16(_ at: Int) -> Int {
            guard at >= 0, at + 2 <= count else { return 0 }
            return Int(bytes[bytes.startIndex + at]) | Int(bytes[bytes.startIndex + at + 1]) << 8
        }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        func i16(_ at: Int) -> Int { Int(Int16(truncatingIfNeeded: u16(at))) }
        func i32(_ at: Int) -> Int { Int(Int32(truncatingIfNeeded: u32(at))) }
        /// A place no page has, as a damaged file gives, is 0.
        func float(_ at: Int) -> Double {
            let value = Double(Float(bitPattern: UInt32(truncatingIfNeeded: u32(at))))
            return value.isFinite ? value : 0
        }
        func matrix(_ at: Int) -> Matrix {
            Matrix(m11: float(at), m12: float(at + 4), m21: float(at + 8), m22: float(at + 12), dx: float(at + 16), dy: float(at + 20))
        }
        func wide(_ at: Int, _ letters: Int) -> String { String(decoding: (0..<letters).map { UInt16(u16(at + $0 * 2)) }, as: UTF16.self) }
        func narrow(_ at: Int, _ letters: Int) -> String { String(data: data(at, letters), encoding: .windowsCP1252) ?? "" }
    }
}
