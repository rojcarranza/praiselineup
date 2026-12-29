import Compression
import Foundation

/// The text of a Word (.docx) file: iOS cannot open one as an attributed string, so this reads the zip's word/document.xml
/// and joins each paragraph's runs, a tab as a tab and a line break as a new line.
enum WordDocument {
    static func text(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url), let xml = entry("word/document.xml", in: data) else { return nil }
        let parser = XMLParser(data: xml)
        let reader = Reader()
        parser.delegate = reader
        return parser.parse() ? reader.lines.joined(separator: "\n") : nil
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var lines: [String] = []
        private var line = ""
        private var inText = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            switch name {
            case "w:t": inText = true
            case "w:tab": line += "\t"
            case "w:br", "w:cr":
                lines.append(line)
                line = ""
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { if inText { line += string } }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "w:t" { inText = false }
            if name == "w:p" {
                lines.append(line)
                line = ""
            }
        }
    }

    /// Whether one of the pictures a Word file holds is as asked.
    static func hasPicture(url: URL, where isAsked: (Data) -> Bool) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return firstEntry(in: data) { $0.hasPrefix("word/media/") && isAsked($1()) } != nil
    }

    /// One file of a zip archive.
    static func entry(_ name: String, in zip: Data) -> Data? { firstEntry(in: zip) { entryName, _ in entryName == name } }

    /// No document's text or picture is larger; a file can claim any size, and the room for it is taken before it is read.
    private static let largestEntry = 200_000_000

    /// The first file of a zip archive that is wanted, found through its central directory and inflated when deflated, one at a time. One that
    /// cannot be inflated is empty.
    private static func firstEntry(in zip: Data, isWanted: (String, () -> Data) -> Bool) -> Data? {
        let bytes = [UInt8](zip)
        func u16(_ at: Int) -> Int { at + 2 <= bytes.count ? Int(bytes[at]) | Int(bytes[at + 1]) << 8 : 0 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        guard bytes.count > 22, let end = (0...(bytes.count - 22)).reversed().first(where: { u32($0) == 0x0605_4b50 }) else { return nil }
        var at = u32(end + 16)
        for _ in 0..<u16(end + 10) where u32(at) == 0x0201_4b50 {
            let method = u16(at + 10)
            let packed = u32(at + 20)
            let size = u32(at + 24)
            let nameLength = u16(at + 28)
            let extra = u16(at + 30)
            let comment = u16(at + 32)
            let local = u32(at + 42)
            guard at + 46 + nameLength <= bytes.count else { break }
            let entryName = String(decoding: bytes[(at + 46)..<(at + 46 + nameLength)], as: UTF8.self)
            at += 46 + nameLength + extra + comment
            guard u32(local) == 0x0403_4b50 else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + packed <= bytes.count, size <= largestEntry else { continue }
            func unpacked() -> Data {
                let packedBytes = Array(bytes[start..<(start + packed)])
                if method == 0 { return Data(packedBytes) }
                guard method == 8 else { return Data() }
                var out = [UInt8](repeating: 0, count: size)
                let written = compression_decode_buffer(&out, size, packedBytes, packed, nil, COMPRESSION_ZLIB)
                return written == size ? Data(out) : Data()
            }
            if isWanted(entryName, unpacked) { return unpacked() }
        }
        return nil
    }
}
