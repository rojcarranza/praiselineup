import ChordKit
import Foundation

/// The name a person gives the tab of their own songs (PLS-524). The tab shows it as typed, so only characters every font draws are allowed:
/// letters of any script (with up to two accent marks), decimal numbers, spaces and ' ’ - . , & ( ).
public enum LibraryName: Sendable {
    public static let maxLength = 20
    private static let punctuation: Set<Unicode.Scalar> = ["'", "\u{2019}", "-", ".", ",", "&", "(", ")"]

    public enum Problem: Equatable, Sendable {
        /// Only letters, numbers, spaces and ' ’ - . , & ( ) are allowed.
        case characters
        case tooLong
        /// Nothing but punctuation.
        case noLetter
        /// The same as All, Songbook or a group's name.
        case taken
    }

    public enum Result: Equatable, Sendable {
        /// Saves this name; nil is the default name.
        case name(String?)
        case problem(Problem)
    }

    /// Runs of spaces, tabs and line breaks become one space, both ends are trimmed, and the text is NFC.
    public static func clean(_ raw: String) -> String {
        raw.precomposedStringWithCanonicalMapping.split(whereSeparator: { $0.unicodeScalars.allSatisfy { $0.properties.isWhitespace } }).joined(separator: " ")
    }

    /// A letter or decimal number that draws: never one Unicode marks as ignorable, such as a Hangul filler, which shows as blank space.
    private static func isLetterOrNumber(_ scalar: Unicode.Scalar) -> Bool {
        guard !scalar.properties.isDefaultIgnorableCodePoint else { return false }
        return switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber: true
        default: false
        }
    }

    /// A mark that joins the letter before it: an accent, but never an invisible mark such as a variation selector, and never a keycap.
    private static func isAccent(_ scalar: Unicode.Scalar) -> Bool {
        guard !scalar.properties.isDefaultIgnorableCodePoint else { return false }
        return switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark: true
        default: false
        }
    }

    private static func isAllowed(_ character: Character) -> Bool {
        let scalars = Array(character.unicodeScalars)
        guard let first = scalars.first else { return false }
        if scalars.count == 1, first == " " || punctuation.contains(first) { return true }
        return isLetterOrNumber(first) && scalars.count <= 3 && scalars.dropFirst().allSatisfy(isAccent)
    }

    /// What `raw` becomes, or why it is refused. `taken` are the other tabs' names. Empty text is the default name.
    public static func check(_ raw: String, taken: [String] = []) -> Result {
        let name = clean(raw)
        if name.isEmpty { return .name(nil) }
        guard name.allSatisfy(isAllowed) else { return .problem(.characters) }
        guard name.count <= maxLength else { return .problem(.tooLong) }
        guard name.unicodeScalars.contains(where: isLetterOrNumber) else { return .problem(.noLetter) }
        let key = SongTags.key(name)
        guard !taken.contains(where: { SongTags.key($0) == key }) else { return .problem(.taken) }
        return .name(name)
    }

    public static func message(_ problem: Problem) -> String {
        switch problem {
        case .characters: String(localized: "Use letters, numbers, spaces and ' ’ - . , & ( ) only.")
        case .tooLong: String(localized: "Use \(maxLength) characters or fewer.")
        case .noLetter: String(localized: "Include at least one letter or number.")
        case .taken: String(localized: "Another tab already has this name.")
        }
    }
}
