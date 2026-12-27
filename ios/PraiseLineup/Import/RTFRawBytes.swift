import Foundation

/// RTF can store a picture as raw bytes, whose number its `\bin` control word gives. The system's reader takes the braces among those bytes for the
/// file's own, so a picture with one `}` too many ends the text there, with no error, and the rest of the song is lost.
enum RTFRawBytes {
    /// The file with each run of raw bytes written as hexadecimal digits, RTF's usual form for a picture, which the reader steps over whole. Nil when
    /// the picture's group does not end right after a run, as in a file cut off there or one whose number is wrong: nothing then tells the picture
    /// from the words after it.
    static func writtenAsDigits(in file: Data) -> Data? {
        guard file.range(of: Data(#"\bin"#.utf8)) != nil else { return file }
        let bytes = [UInt8](file)
        var written = Data()
        var copied = 0
        var at = 0
        while let backslash = bytes[at...].firstIndex(of: UInt8(ascii: "\\")) {
            let word = bytes[(backslash + 1)...].prefix { isLetter($0) }
            guard !word.isEmpty else {
                // An escaped sign, which may itself be a backslash.
                at = min(backslash + 2, bytes.count)
                continue
            }
            at = word.endIndex
            guard word.elementsEqual("bin".utf8) else { continue }
            let number = bytes[at...].prefix { isDigit($0) }
            guard let count = number.isEmpty ? 0 : Int(String(decoding: number, as: UTF8.self)) else { return nil }
            at = number.endIndex
            if at < bytes.count, bytes[at] == UInt8(ascii: " ") { at += 1 }
            guard count > 0 else { continue }
            guard count <= bytes.count - at else { return nil }
            let end = at + count
            guard bytes[end...].first(where: { !isSpace($0) }) == UInt8(ascii: "}") else { return nil }
            written.append(contentsOf: bytes[copied..<backslash])
            // Ends the control word before it, whose number the digits would otherwise lengthen.
            written.append(UInt8(ascii: " "))
            for byte in bytes[at..<end] {
                written.append(digits[Int(byte >> 4)])
                written.append(digits[Int(byte & 0xF)])
            }
            at = end
            copied = end
        }
        written.append(contentsOf: bytes[copied...])
        return written
    }

    private static let digits = Array("0123456789abcdef".utf8)

    private static func isLetter(_ byte: UInt8) -> Bool {
        UInt8(ascii: "a")...UInt8(ascii: "z") ~= byte || UInt8(ascii: "A")...UInt8(ascii: "Z") ~= byte
    }

    private static func isDigit(_ byte: UInt8) -> Bool { UInt8(ascii: "0")...UInt8(ascii: "9") ~= byte }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r") }
}
