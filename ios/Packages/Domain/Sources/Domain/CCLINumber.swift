import Foundation

/// A song's CCLI number as its credits line writes it ("CCLI Song #22025"), read by the song editor, the import review and the share panel.
public enum CCLINumber: Sendable {
    public static func find(in credits: [String]) -> String? {
        credits.lazy.compactMap { line -> String? in
            guard let range = line.range(of: "CCLI Song #") else { return nil }
            let digits = line[range.upperBound...].prefix { $0.isNumber }
            return digits.isEmpty ? nil : String(digits)
        }.first
    }
}
