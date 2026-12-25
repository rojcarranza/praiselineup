/// A dotted app version such as `1.4` or `1.4.2`, compared number by number as the server compares it: a missing part counts as 0.
public struct AppVersion: Comparable, Sendable {
    /// Without the zeros at the end, so `1.4` and `1.4.0` hold the same parts.
    private let parts: [UInt]

    /// Nil unless every dotted part is a whole number.
    public init?(_ text: String) {
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        var numbers = pieces.compactMap { UInt($0) }
        guard numbers.count == pieces.count else { return nil }
        while numbers.last == 0 { numbers.removeLast() }
        parts = numbers
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}
