import Foundation

/// The nine named colours a person can give a group or a library (PLS-89). None is red, which the app keeps for deleting, or the bright orange it
/// keeps for live moments.
public enum GroupColor: String, CaseIterable, Codable, Hashable, Sendable {
    case green, teal, sky, indigo, violet, berry, gold, earth, gray

    public var title: String {
        switch self {
        case .green: String(localized: "Green")
        case .teal: String(localized: "Teal")
        case .sky: String(localized: "Sky")
        case .indigo: String(localized: "Indigo")
        case .violet: String(localized: "Violet")
        case .berry: String(localized: "Berry")
        case .gold: String(localized: "Gold")
        case .earth: String(localized: "Earth")
        case .gray: String(localized: "Gray")
        }
    }

    /// The order automatic colours are handed out in: a first church is green, a first band gold, then each next group takes the next free one.
    /// Gray is never handed out: it is the colour Mine wears until someone picks another.
    public static let automaticOrder: [GroupColor] = [.green, .gold, .teal, .sky, .indigo, .violet, .berry, .earth]

    /// The CSS token names this colour reads, for the parity test.
    public static let parts = ["solid", "glyph", "soft", "text"]
}

/// The icons a person can give a group or a library. All but one are Apple's symbols; the cross is drawn, since Apple's set has none.
public enum GroupIcon: String, CaseIterable, Codable, Hashable, Sendable {
    case church, cross, dove, bible, praise, flame, heart, sunrise, star, house, leaf, mountain, water, note, mic, guitars, keys, wave
    case person, sheet, openbook, books, folder, bookmark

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
        case .person: String(localized: "Person")
        case .sheet: String(localized: "Sheet music")
        case .openbook: String(localized: "Open book")
        case .books: String(localized: "Books")
        case .folder: String(localized: "Folder")
        case .bookmark: String(localized: "Bookmark")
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
        case .person: "person.crop.circle"
        case .sheet: "music.pages"
        case .openbook: "book"
        case .books: "books.vertical"
        case .folder: "folder"
        case .bookmark: "bookmark"
        }
    }
}

/// The icon and colour a group or a library shows for this person.
public struct GroupLook: Hashable, Sendable {
    public var icon: GroupIcon
    public var color: LookColor

    public init(icon: GroupIcon, color: LookColor) {
        self.icon = icon
        self.color = color
    }

    public init(icon: GroupIcon, color: GroupColor) { self.init(icon: icon, color: .named(color)) }

    /// The look the server's two keys name, or nil when this version does not know both (a newer server's).
    public init?(iconKey: String, colorKey: String) {
        guard let icon = GroupIcon(rawValue: iconKey), let color = LookColor(key: colorKey) else { return nil }
        self.init(icon: icon, color: color)
    }
}
