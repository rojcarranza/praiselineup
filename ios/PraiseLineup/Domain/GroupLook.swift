import SwiftUI

/// The eight colours a person can give a group (PLS-89). None is red, which the app keeps for deleting, or the bright orange it keeps for live moments.
enum GroupColor: String, CaseIterable, Codable, Hashable {
    case green, teal, sky, indigo, violet, berry, gold, earth

    var title: String { rawValue.capitalized }

    /// The order automatic colours are handed out in: a first church is green, a first band gold, then each next group takes the next free one.
    static let automaticOrder: [GroupColor] = [.green, .gold, .teal, .sky, .indigo, .violet, .berry, .earth]

    /// The tile behind a group's icon.
    var solid: Color { PLColor.token("look-\(rawValue)-solid") }
    /// The icon on that tile.
    var glyph: Color { PLColor.token("look-\(rawValue)-glyph") }
    /// A tag's background.
    var soft: Color { PLColor.token("look-\(rawValue)-soft") }
    /// A tag's words.
    var text: Color { PLColor.token("look-\(rawValue)-text") }

    /// The CSS token names this colour reads, for the parity test.
    static let parts = ["solid", "glyph", "soft", "text"]
}

/// The eighteen icons a person can give a group. Seventeen are Apple's symbols; the cross is drawn, since Apple's set has none.
enum GroupIcon: String, CaseIterable, Codable, Hashable {
    case church, cross, dove, bible, praise, flame, heart, sunrise, star, house, leaf, mountain, water, note, mic, guitars, keys, wave

    var title: String {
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
    var symbol: String? {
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
struct GroupLook: Equatable, Hashable {
    var icon: GroupIcon
    var color: GroupColor

    /// What a group of this kind wears before anyone picks: a church its columns, a band its waveform.
    static func icon(for kind: GroupKind) -> GroupIcon { kind == .band ? .wave : .church }

    /// Every group's look: the one its record carries when it is one this version knows, otherwise today's icon for its kind and the next free colour.
    /// A value this version does not know (a newer server's) falls back the same way. Groups without a colour are handed one in id order, so the answer
    /// does not move when another group is added or renamed.
    static func resolve(_ churches: [ChurchDTO]) -> [UUID: GroupLook] {
        var looks: [UUID: GroupLook] = [:]
        var taken: [GroupColor] = []
        for church in churches {
            guard let color = church.color.flatMap(GroupColor.init(rawValue:)) else { continue }
            looks[church.id] = GroupLook(icon: church.icon.flatMap(GroupIcon.init(rawValue:)) ?? icon(for: church.kind), color: color)
            taken.append(color)
        }
        let waiting = churches.sorted { $0.id.uuidString < $1.id.uuidString }.filter { looks[$0.id] == nil }
        func give(_ color: GroupColor, to church: ChurchDTO) {
            taken.append(color)
            looks[church.id] = GroupLook(icon: church.icon.flatMap(GroupIcon.init(rawValue:)) ?? icon(for: church.kind), color: color)
        }
        // A first church is green and a first band gold, whatever order the groups are in; every other group takes the next free colour.
        for (kind, color) in [(GroupKind.church, GroupColor.green), (.band, .gold)] where !taken.contains(color) {
            if let first = waiting.first(where: { $0.kind == kind }) { give(color, to: first) }
        }
        for church in waiting where looks[church.id] == nil {
            give(GroupColor.automaticOrder.first { !taken.contains($0) } ?? GroupColor.automaticOrder[taken.count % GroupColor.automaticOrder.count], to: church)
        }
        return looks
    }
}

/// `PUT churches/{id}/look`: this person's own icon and colour for a group.
struct GroupLookBody: Encodable { var icon: String; var color: String }

extension ChurchStore {
    /// A group's look for this person; a group this phone does not know shows as a church's default.
    func look(of id: UUID) -> GroupLook {
        GroupLook.resolve(groups.map(\.church))[id] ?? GroupLook(icon: .church, color: .green)
    }

    /// The open group's look, for the Settings row and the iPad name card.
    var openLook: GroupLook? { state.account?.church.map { look(of: $0.id) } }

    /// Whether the group marks show under a group's page titles: only people in two or more groups need them.
    var showsGroupMark: Bool { hasSeveralGroups }

    /// A pick the server accepted, or one kept on this phone alone: the group's record carries it from now on, and a refresh that names no look keeps it.
    func applyLook(_ look: GroupLook, to id: UUID) {
        mutate { state in
            if state.account?.church?.id == id {
                state.account?.church?.icon = look.icon.rawValue; state.account?.church?.color = look.color.rawValue
            } else {
                state.parked?[id.uuidString]?.church.icon = look.icon.rawValue; state.parked?[id.uuidString]?.church.color = look.color.rawValue
            }
        }
    }

    /// The group's record from the server with the look this phone already knows put back when the server names none (an older server).
    func keepingLook(_ church: ChurchDTO) -> ChurchDTO { state.keepingLook(church) }
}

extension ChurchState {
    func keepingLook(_ church: ChurchDTO) -> ChurchDTO {
        guard church.icon == nil || church.color == nil else { return church }
        let known = account?.church?.id == church.id ? account?.church : parked?[church.id.uuidString]?.church
        var kept = church
        if kept.icon == nil { kept.icon = known?.icon }
        if kept.color == nil { kept.color = known?.color }
        return kept
    }
}
