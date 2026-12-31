// A vector drawing as Word and RTF files keep one between their words: the records of EMF, EMF+ and WMF, laid out as Microsoft publishes them
// ([MS-EMF], [MS-EMFPLUS], [MS-WMF]), with the text, lines and picture a test asks for

import Compression
import UIKit

struct WindowsDrawingSample {
    enum Format: CaseIterable, Sendable { case emf, zippedEMF, emfPlus, wmf, wmfWithoutItsHeader }

    /// The writing, a line under a line, in a monospaced font 12 points high.
    var text = ""
    /// Each letter written by a record of its own, as some programs do.
    var isLetterByLetter = false
    var lineCount = 0
    var picture: UIImage?
    /// An EMF+ drawing's picture record that is this many bytes long; its first 40 are its header, the last number of which says it is a picture file.
    var pictureRecordSize: Int?

    func data(_ format: Format) -> Data {
        switch format {
        case .emf: emf(isPlus: false)
        case .zippedEMF: Self.zipped(emf(isPlus: false))
        case .emfPlus: emf(isPlus: true)
        case .wmf: wmf(hasFileHeader: true)
        case .wmfWithoutItsHeader: wmf(hasFileHeader: false)
        }
    }

    // MARK: The writing

    private static let height = 240
    private static let letterWidth = 144

    private var runs: [(text: String, x: Int, y: Int)] {
        text.components(separatedBy: "\n").enumerated().flatMap { row, line in
            let y = 400 + row * 320
            if isLetterByLetter {
                return line.enumerated().filter { $0.element != " " }.map { (String($0.element), 400 + $0.offset * Self.letterWidth, y) }
            }
            return line.isEmpty ? [] : [(line, 400, y)]
        }
    }

    // MARK: EMF

    private func emf(isPlus: Bool) -> Data {
        var records: [Data] = []
        func add(_ kind: Int, _ body: Data) {
            let padded = body + Data(count: (4 - body.count % 4) % 4)
            records.append(Self.le(kind) + Self.le(8 + padded.count) + padded)
        }
        for index in 0..<lineCount {
            add(27, Self.le(index * 100) + Self.le(0))
            add(54, Self.le(index * 100) + Self.le(900))
        }
        if isPlus {
            func plus(_ kind: Int, _ body: Data) -> Data {
                let padded = body + Data(count: (4 - body.count % 4) % 4)
                return Self.le(kind, 2) + Self.le(0, 2) + Self.le(12 + padded.count) + Self.le(padded.count) + padded
            }
            var comment = plus(0x4001, Self.le(0) + Self.le(0) + Self.le(96) + Self.le(96))
            for run in runs {
                let box = [Double(run.x) / 20, Double(run.y) / 20, 500, 14].map { Self.le(Int(Float($0).bitPattern)) }.reduce(Data(), +)
                let head = Self.le(0) + Self.le(0) + Self.le(run.text.utf16.count) + box
                comment += plus(0x401C, head + Self.wide(run.text))
            }
            if let size = pictureRecordSize {
                let head = [Self.le(0x4008, 2), Self.le(0x500, 2), Self.le(size), Self.le(size - 12), Self.le(0), Self.le(1), Data(count: 16), Self.le(1)]
                comment += head.reduce(Data(), +).prefix(size)
            }
            comment += plus(0x4002, Data())
            add(70, Self.le(4 + comment.count) + Data("EMF+".utf8) + comment)
        } else {
            // A font, 92 bytes of it, picked before the text.
            add(82, Self.le(1) + Self.le(-Self.height) + Data(count: 24) + Self.wide("Courier New") + Data(count: 42))
            add(37, Self.le(1))
            for run in runs {
                let count = run.text.utf16.count
                let letters = Self.wide(run.text) + Data(count: run.text.utf16.count % 2 * 2)
                let place: [Data] = [Data(count: 16), Self.le(1), Self.le(0), Self.le(0), Self.le(run.x), Self.le(run.y)]
                let about: [Data] = [Self.le(count), Self.le(76), Self.le(0), Data(count: 16), Self.le(76 + letters.count), letters]
                let widths = [Data](repeating: Self.le(Self.letterWidth), count: count)
                add(84, (place + about + widths).reduce(Data(), +))
            }
        }
        if let picture {
            let bitmap = Self.bitmap(picture)
            let place: [Data] = [Data(count: 40), Self.le(80), Self.le(40), Self.le(120), Self.le(bitmap.count - 40), Data(count: 16), bitmap]
            add(81, place.reduce(Data(), +))
        }
        add(14, Self.le(0) + Self.le(16) + Self.le(20))
        let body = records.reduce(Data(), +)
        let start: [Data] = [Self.le(1), Self.le(108), Data(count: 32), Data(" EMF".utf8), Self.le(0x10000), Self.le(108 + body.count)]
        let counts: [Data] = [Self.le(records.count + 1), Self.le(2, 2), Self.le(0, 2), Self.le(0), Self.le(0), Self.le(0)]
        let screen: [Data] = [Self.le(1920), Self.le(1080), Self.le(508), Self.le(286), Data(count: 20)]
        let header = (start + counts + screen).reduce(Data(), +)
        return header + body
    }

    // MARK: WMF

    private func wmf(hasFileHeader: Bool) -> Data {
        var records: [Data] = []
        func add(_ kind: Int, _ body: Data) {
            let padded = body + Data(count: body.count % 2)
            records.append(Self.le((6 + padded.count) / 2) + Self.le(kind, 2) + padded)
        }
        for index in 0..<lineCount {
            add(0x0214, Self.le(0, 2) + Self.le(index * 100, 2))
            add(0x0213, Self.le(900, 2) + Self.le(index * 100, 2))
        }
        // A brush, then a font: the font is the list's second.
        add(0x02FC, Data(count: 8))
        add(0x02FB, Self.le(-Self.height, 2) + Data(count: 16) + Data("Courier New".utf8) + Data(count: 1))
        add(0x012D, Self.le(1, 2))
        for run in runs {
            let letters = run.text.data(using: .windowsCP1252)!
            let steps = letters.map { _ in Self.le(Self.letterWidth, 2) }.reduce(Data(), +)
            add(
                0x0A32,
                Self.le(run.y, 2) + Self.le(run.x, 2) + Self.le(letters.count, 2) + Self.le(0, 2) + letters + Data(count: letters.count % 2) + steps)
        }
        if let picture { add(0x0F43, Self.le(0x00CC_0020) + Self.le(0, 2) + Data(count: 16) + Self.bitmap(picture)) }
        add(0, Data())
        let body = records.reduce(Data(), +)
        let header =
            Self.le(1, 2) + Self.le(9, 2) + Self.le(0x300, 2) + Self.le((18 + body.count) / 2) + Self.le(2, 2)
            + Self.le(records.map(\.count).max()! / 2) + Self.le(0, 2)
        let file = Self.le(0x9AC6_CDD7) + Data(count: 18)
        return (hasFileHeader ? file : Data()) + header + body
    }

    // MARK: Bytes

    private static func le(_ value: Int, _ width: Int = 4) -> Data { Data((0..<width).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }

    private static func wide(_ text: String) -> Data { text.utf16.map { le(Int($0), 2) }.reduce(Data(), +) }

    /// The picture as a drawing holds one: a header of 40 bytes, then the pixels from the bottom row up. A pixel is a point: an iPhone's own three a
    /// point make a Word file of 39 MB, past the 25 MB the app opens.
    private static func bitmap(_ picture: UIImage) -> Data {
        let image = picture.cgImage!
        let (width, height) = (Int(picture.size.width), Int(picture.size.height))
        var pixels = Data(count: width * height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return le(40) + le(width) + le(height) + le(1, 2) + le(32, 2) + le(0) + le(pixels.count) + Data(count: 16) + pixels
    }

    private static func zipped(_ data: Data) -> Data {
        var packed = [UInt8](repeating: 0, count: data.count + 1_000)
        let count = compression_encode_buffer(&packed, packed.count, [UInt8](data), data.count, nil, COMPRESSION_ZLIB)
        let header = Data([0x1F, 0x8B, 8, 8, 0, 0, 0, 0, 0, 0]) + Data("image1.emf".utf8) + Data(count: 1)
        return header + Data(packed[..<count]) + Data(count: 4) + le(data.count)
    }
}
