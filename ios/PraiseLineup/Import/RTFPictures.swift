import Foundation

/// The PNG, JPEG, EMF and WMF pictures of an RTF file, which writes a picture as a group: control words that say its kind and size, then its bytes as
/// hexadecimal digits, on one line or many. The file is walked once, so a damaged one takes no longer than a whole one.
enum RTFPictures {
    private static let kinds: Set = ["pngblip", "jpegblip", "emfblip", "wmetafile"]

    static func contains(in file: Data, where isAsked: (Data) -> Bool) -> Bool {
        let bytes = [UInt8](file)
        var at = 0
        while at < bytes.count {
            guard bytes[at] == UInt8(ascii: "\\") else {
                at += 1
                continue
            }
            let word = controlWord(bytes, &at)
            // Word's copy of the picture before it, as a WMF for programs that read nothing else.
            if word == "nonshppict" { _ = picture(bytes, &at) }
            if kinds.contains(word), isAsked(picture(bytes, &at)) { return true }
        }
        return false
    }

    /// The digits up to the end of the group, without those of a group inside it, which holds the picture's own id.
    private static func picture(_ bytes: [UInt8], _ at: inout Int) -> Data {
        var picture = Data()
        var high: UInt8?
        var depth = 0
        while at < bytes.count {
            switch bytes[at] {
            case UInt8(ascii: "\\"):
                _ = controlWord(bytes, &at)
                continue
            case UInt8(ascii: "{"): depth += 1
            case UInt8(ascii: "}"):
                if depth == 0 { return picture }
                depth -= 1
            case let byte where depth == 0:
                guard let digit = Character(UnicodeScalar(byte)).hexDigitValue.map(UInt8.init) else { break }
                if let first = high {
                    picture.append(first << 4 | digit)
                    high = nil
                } else {
                    high = digit
                }
            default: break
            }
            at += 1
        }
        return picture
    }

    /// Steps over a backslash, its word, the word's number and the one space that ends it. An escaped sign has no word.
    private static func controlWord(_ bytes: [UInt8], _ at: inout Int) -> String {
        at += 1
        let start = at
        while at < bytes.count, UInt8(ascii: "a")...UInt8(ascii: "z") ~= bytes[at] || UInt8(ascii: "A")...UInt8(ascii: "Z") ~= bytes[at] { at += 1 }
        guard at > start else {
            at += 1
            return ""
        }
        let word = String(decoding: bytes[start..<at], as: UTF8.self)
        if at < bytes.count, bytes[at] == UInt8(ascii: "-") { at += 1 }
        while at < bytes.count, UInt8(ascii: "0")...UInt8(ascii: "9") ~= bytes[at] { at += 1 }
        if at < bytes.count, bytes[at] == UInt8(ascii: " ") { at += 1 }
        return word
    }
}
