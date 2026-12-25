import Foundation

/// The eight colours a person can give a group (PLS-89). None is red, which the app keeps for deleting, or the bright orange it keeps for live moments.
public enum GroupColor: String, CaseIterable, Codable, Hashable, Sendable {
    case green, teal, sky, indigo, violet, berry, gold, earth

    public var title: String { rawValue.capitalized }

    /// The order automatic colours are handed out in: a first church is green, a first band gold, then each next group takes the next free one.
    public static let automaticOrder: [GroupColor] = [.green, .gold, .teal, .sky, .indigo, .violet, .berry, .earth]

    /// The CSS token names this colour reads, for the parity test.
    public static let parts = ["solid", "glyph", "soft", "text"]
}

/// The eighteen icons a person can give a group. Seventeen are Apple's symbols; the cross is drawn, since Apple's set has none.
public enum GroupIcon: String, CaseIterable, Codable, Hashable, Sendable {
    case church, cross, dove, bible, praise, flame, heart, sunrise, star, house, leaf, mountain, water, note, mic, guitars, keys, wave

    public var title: String {
        switch self {
        case .church: String(localized: "Church")
        case .cross: String(localized: "Cross")
        case .dove: String(localized: "Dove")
        case .bible: String(localized: "Bible")
        case .praise: String(localized: "Praise")
        case .flame: String(localized: "Flame")
        case .heart: String(localized: "Heart")
        case .sunrise: String(localized: "Sunrise")
        case .star: String(localized: "Star")
        case .house: String(localized: "House")
        case .leaf: String(localized: "Leaf")
        case .mountain: String(localized: "Mountain")
        case .water: String(localized: "Water")
        case .note: String(localized: "Music note")
        case .mic: String(localized: "Microphone")
        case .guitars: String(localized: "Guitars")
        case .keys: String(localized: "Keys")
        case .wave: String(localized: "Wave")
        }
    }

    /// The SF Symbol, or nil for the drawn cross.
    public var symbol: String? {
        switch self {
        case .church: "building.columns"
        case .cross: nil
        case .dove: "bird"
        case .bible: "book.closed"
        case .praise: "hands.sparkles"
        case .flame: "flame"
        case .heart: "heart"
        case .sunrise: "sunrise"
        case .star: "star"
        case .house: "house"
        case .leaf: "leaf"
        case .mountain: "mountain.2"
        case .water: "drop"
        case .note: "music.note"
        case .mic: "music.mic"
        case .guitars: "guitars"
        case .keys: "pianokeys"
        case .wave: "waveform"
        }
    }
}

/// The icon and colour a group shows for this person.
public struct GroupLook: Equatable, Hashable, Sendable {
    public var icon: GroupIcon
    public var color: GroupColor

    public init(icon: GroupIcon, color: GroupColor) {
        self.icon = icon
        self.color = color
    }
}
