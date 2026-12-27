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

    /// The pictures a Word file holds.
    static func pictures(url: URL) -> [Data] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return entries(in: data) { $0.hasPrefix("word/media/") }
    }

    /// One file of a zip archive.
    static func entry(_ name: String, in zip: Data) -> Data? { entries(in: zip) { $0 == name }.first }

    /// The files of a zip archive with a wanted name, found through its central directory and inflated when deflated; one that cannot be
    /// inflated is left out.
    private static func entries(in zip: Data, named isWanted: (String) -> Bool) -> [Data] {
        let bytes = [UInt8](zip)
        func u16(_ at: Int) -> Int { at + 2 <= bytes.count ? Int(bytes[at]) | Int(bytes[at + 1]) << 8 : 0 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        var found: [Data] = []
        guard bytes.count > 22, let end = (0...(bytes.count - 22)).reversed().first(where: { u32($0) == 0x0605_4b50 }) else { return found }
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
            guard isWanted(entryName), u32(local) == 0x0403_4b50 else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + packed <= bytes.count else { continue }
            let packedBytes = Array(bytes[start..<(start + packed)])
            if method == 0 { found.append(Data(packedBytes)) }
            guard method == 8 else { continue }
            var out = [UInt8](repeating: 0, count: size)
            let written = compression_decode_buffer(&out, size, packedBytes, packed, nil, COMPRESSION_ZLIB)
            if written == size { found.append(Data(out)) }
        }
        return found
    }
}
