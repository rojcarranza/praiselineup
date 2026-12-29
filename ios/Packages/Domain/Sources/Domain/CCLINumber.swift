import Foundation

/// A song's CCLI number as its credits line writes it ("CCLI Song #22025"), read by the song editor, the import review and the share panel.
public enum CCLINumber: Sendable {
    public static func find(in credits: [String]) -> String? {
        // A combined song's copyright line can hold its second song's number, so the line that is a number and nothing more comes first.
        if let number = credits.lazy.compactMap(SongCredits.number).first { return number }
        return credits.lazy.compactMap { line -> String? in
            guard let range = line.range(of: "CCLI Song #") else { return nil }
            let digits = line[range.upperBound...].prefix { $0.isNumber }
            return digits.isEmpty ? nil : String(digits)
        }.first
    }

    /// The number a `{ccli}` line or a typed field gives, as digits alone: its first run of digits, however they are parted. "7014 123" gives
    /// 7014123 and "22025 / Licence 99" gives 22025; nil when it holds no digit.
    public static func plain(_ text: String) -> String? {
        let number = text.drop { !$0.isNumber }.prefix(while: isInNumber).filter(\.isNumber)
        return number.isEmpty ? nil : number
    }

    /// What may stand among the digits of one number.
    static func isInNumber(_ character: Character) -> Bool { character.isNumber || character == " " || character == "-" }
}
