import Domain
import SwiftUI

extension Store {
    /// A group's look for this person; a group this phone does not know shows as a church's default.
    func look(of id: UUID) -> GroupLook {
        GroupLook.resolve(groups.map(\.church))[id] ?? GroupLook(icon: .church, color: .green)
    }

    /// The open group's look, for the Settings row and the iPad name card.
    var openLook: GroupLook? { contentState.account?.church.map { look(of: $0.id) } }

    /// Whether the group marks show under a group's page titles: only people in two or more groups need them.
    var showsGroupMark: Bool { hasSeveralGroups }

    /// A pick the server accepted, or one kept on this phone alone: the group's record carries it from now on, and a refresh that names no look keeps it.
    func applyLook(_ look: GroupLook, to id: UUID) {
        mutate { state in
            if state.account?.church?.id == id {
                state.account?.church?.icon = look.icon.rawValue
                state.account?.church?.color = look.color.key
            } else {
                state.parked[id.uuidString]?.church.icon = look.icon.rawValue
                state.parked[id.uuidString]?.church.color = look.color.key
            }
        }
    }
}

extension SavedState {
    /// The group's record from the server with what this phone knows better put back: the look when the server names none (an older server), and
    /// the parts while a change of them made here has not reached the server, whose copy is older.
    func keepingOwn(_ church: GroupDTO) -> GroupDTO {
        guard let held = groups[church.id.uuidString] else { return church }
        var kept = church
        if kept.icon == nil { kept.icon = held.church.icon }
        if kept.color == nil { kept.color = held.church.color }
        if held.rows.sync?.outbox.contains(.parts) == true { kept.parts = held.church.parts }
        return kept
    }
}

extension GroupLook {
    /// What a group of this kind wears before anyone picks: a church its columns, a band its waveform.
    static func icon(for kind: GroupKind) -> GroupIcon { kind == .band ? .wave : .church }

    /// Every group's look: the one its record carries when it is one this version knows, otherwise today's icon for its kind and the next free colour.
    /// A value this version does not know (a newer server's) falls back the same way. Groups without a colour are handed one in id order, so the answer
    /// does not move when another group is added or renamed.
    static func resolve(_ churches: [GroupDTO]) -> [UUID: GroupLook] {
        var looks: [UUID: GroupLook] = [:]
        var taken: [GroupColor] = []
        for church in churches {
            guard let color = church.color.flatMap(LookColor.init(key:)) else { continue }
            looks[church.id] = GroupLook(icon: church.icon.flatMap(GroupIcon.init(rawValue:)) ?? icon(for: church.kind), color: color)
            if case .named(let name) = color { taken.append(name) }
        }
        let waiting = churches.sorted { $0.id.uuidString < $1.id.uuidString }.filter { looks[$0.id] == nil }
        func give(_ color: GroupColor, to church: GroupDTO) {
            taken.append(color)
            looks[church.id] = GroupLook(icon: church.icon.flatMap(GroupIcon.init(rawValue:)) ?? icon(for: church.kind), color: color)
        }
        // A first church is green and a first band gold, whatever order the groups are in; every other group takes the next free colour.
        for (kind, color) in [(GroupKind.church, GroupColor.green), (.band, .gold)] where !taken.contains(color) {
            if let first = waiting.first(where: { $0.kind == kind }) { give(color, to: first) }
        }
        for church in waiting where looks[church.id] == nil {
            give(
                GroupColor.automaticOrder.first { !taken.contains($0) } ?? GroupColor.automaticOrder[taken.count % GroupColor.automaticOrder.count], to: church)
        }
        return looks
    }
}
