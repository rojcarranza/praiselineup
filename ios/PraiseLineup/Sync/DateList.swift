import Domain
import Foundation

/// Whether this phone holds the group's date list as the server gives it to this person now (R28, issue #1510).
///
/// `/changes` tells of a date once, to whoever this person was then: a part given to a member this phone does not know yet arrives without
/// the member, and a role that changes moves which drafts this person is given without changing any date. So once the members or the role are
/// read again, the whole list is due again.
///
/// One value holds the state and `after(_:)` makes every move (docs/state-machines/build-plan.md, rules 1 and 2): `SyncState.dateList`
/// is written only by `SyncState.dateList(_:)`.
enum DateList: String, Codable {
    case due
    /// The list was asked for and its answer has not come. Saved, so an answer lost with the app reads as due.
    case asked
    case read

    enum Event: Equatable {
        /// The server said who is in the group, or what this person may do there.
        case groupRead
        case asked
        /// The list was taken; `leftOut` when a date kept a change of this phone's instead, so the server's copy of it is still to come, or the
        /// date still has to go: nothing else says it left, when the server refuses that change.
        case taken(leftOut: Bool)
        /// The answer to a date's first save took the place of the copy a list had brought, which can hold newer parts and songs.
        case copyReplaced
    }

    func after(_ event: Event) -> DateList {
        switch (self, event) {
        case (_, .groupRead), (_, .copyReplaced), (_, .taken(leftOut: true)): .due
        case (_, .asked): .asked
        case (.asked, .taken): .read
        // The group was read again after this list was asked for: the answer may be from before.
        case (.due, .taken), (.read, .taken): self
        }
    }
}

extension SavedState {
    /// The group's whole date list from the server: it is what the phone then holds, the dates that have passed too, except that a date with a
    /// change still waiting to be sent stays as it is here. A date the server does not list was removed, or is a draft this person may not see.
    /// While a new date's first save is not answered, a listed date this phone does not know may be that one, and waits (`SyncState.takeable`).
    mutating func applyDateList(_ dtos: [DateDTO]) {
        let listed = Set(dtos.filter { $0.deletedAt == nil }.map(\.id.uuidString))
        let missing = (services ?? []).map(\.id).filter { Self.isServerID($0) && !listed.contains($0) }
        let gone = missing.filter { !hasPendingSunday($0) }
        let unsent = Set((sync?.firstSaves ?? [:]).keys.filter(hasPendingSunday))
        let taken = sync?.takeable(dtos, id: \.id, known: Set((services ?? []).map(\.id)), unsent: unsent) ?? dtos
        let leftOut = takeDates(taken, gone: gone) || taken.count < dtos.count || gone.count < missing.count
        refreshMyReady()
        sync?.dateList(.taken(leftOut: leftOut))
    }

    /// Puts the server's dates on the schedule and takes the ones it deleted, and `gone`, off it. Answers whether a date was left out because
    /// this phone still has a change of it to send. A deleted one is left out too until the server has answered that change: the answer may be
    /// from while this person could not see the draft, and only the server knows whether the date is still there (issue #1692).
    mutating func takeDates(_ dtos: [DateDTO], gone: [String] = []) -> Bool {
        var leftOut = false
        var all = services ?? []
        var lineupsNow = lineups ?? [:]
        for d in dtos where d.deletedAt == nil {
            let id = d.id.uuidString
            adoptCantMake(d)
            guard !hasPendingSunday(id) else {
                leftOut = true
                continue
            }
            let (service, lineup) = apply(d, from: all.first { $0.id == id }?.lineup ?? .none)
            if let i = all.firstIndex(where: { $0.id == id }) { all[i] = service } else { all.append(service) }
            lineupsNow[id] = lineup
        }
        let deleted = dtos.filter { $0.deletedAt != nil }.map(\.id.uuidString)
        let leaving = deleted.filter { !hasPendingSunday($0) }
        if leaving.count < deleted.count { leftOut = true }
        for id in leaving + gone {
            noteRemoved(id)
            all.removeAll { $0.id == id }
            lineupsNow[id] = nil
            sync?.cantMake.remove(id)
            sync?.unavailable[id] = nil
        }
        services = all.sorted { $0.date < $1.date }
        lineups = lineupsNow
        return leftOut
    }
}
