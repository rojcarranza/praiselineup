import Domain
import Foundation

/// Where a stage-mode song stands in a gig: its set and its place in that set (PRD 7.3 screen 9, "Set 1 · Song 1 of 5").
struct StagePlace: Hashable {
    /// The set's number from 1, its name and how many sets the gig has.
    var set: Int
    var setName: String
    var setCount: Int
    /// The song's number in its set from 1 and how many songs the set holds.
    var number: Int
    var count: Int
}

/// What a page that holds a date's id finds (`SavedState.lookup`).
enum DateLookup: Equatable {
    case here(GroupDate)
    case arriving
    case gone
    case ended(GroupDate)
}

/// What an event page that holds an event's id finds (`SavedState.lookup(event:)`), shaped like `DateLookup`.
enum EventLookup: Equatable {
    case here(GroupEvent)
    /// A server event this phone has not pulled yet (a New event notice can name one first), so it may still come.
    case arriving
    /// Deleted here or by the server, or a local event that is no longer held.
    case gone
}

/// When a song was last in an earlier setlist of the group, for the mark in the setlist editor and in Add from library (PRD screen 8).
struct LastUsed: Equatable {
    var service: GroupDate
    /// The use is one of the `LastUsed.window` counted dates before the planned one.
    var recent: Bool
    /// How many dates before the planned one count as recent.
    static let window = 2
}

/// A band's gigs and rehearsals (PRD M): the leader plans a date with a place and sets, each with a length.
extension Store {
    /// One date by the id a page was opened with, which follows the date to the server's id.
    func service(_ id: String) -> GroupDate? { lineupStore.service(id) }

    /// Dates held by the ids they were opened with, as the ids they go by now (the Schedule's open cards).
    func currentServiceIDs(_ ids: Set<String>) -> Set<String> { Set(ids.map(contentState.currentServiceID)) }

    /// For each song of this group, its latest use before `planned`, read from the whole schedule the editor plans from (the sample one
    /// for a group that is not synced): only services and gigs count, passed or coming, published or draft; a rehearsal, a removed date
    /// (not stored) and the planned date itself do not. `recent` marks a use on one of the 2 counted dates just before.
    func lastUsed(before planned: GroupDate) -> [String: LastUsed] {
        let earlier = fullSchedule.filter { $0.kind != .rehearsal && $0.id != planned.id && $0.date < planned.date }
            .sorted { $0.date > $1.date }
        let recent = Set(earlier.prefix(LastUsed.window).map(\.id))
        var found: [String: LastUsed] = [:]
        for service in earlier.reversed() {
            for songID in contentState.lineup(for: service.id).songIDs { found[songID] = LastUsed(service: service, recent: recent.contains(service.id)) }
        }
        return found
    }

    /// Where a date stands for a page that holds its id: on the schedule, not yet arrived, removed, or passed.
    func lookup(_ id: String) -> DateLookup { contentState.lookup(id) }

    /// True for a date before today that the schedule no longer shows: stage mode on it is practice, played on this phone alone.
    func isPassedDate(_ id: String?) -> Bool {
        guard let id, case .ended = contentState.lookup(id) else { return false }
        return true
    }

    /// The whole schedule to save: every stored date, the ones that have passed too, and a shown date not stored yet (the empty one a
    /// group with no date shows). Saving the shown list would drop every date that has passed.
    var fullSchedule: [GroupDate] {
        let stored = contentState.services ?? []
        return stored + services.filter { shown in !stored.contains { $0.id == shown.id } }
    }

    /// Whether the open group holds this date, by the id it goes by now. A page or sheet can outlive its group, so a write that takes a
    /// date's id asks this first: a date of another group must leave nothing in this one, neither in its rows nor in its queue.
    func holdsDate(_ id: String) -> Bool { fullSchedule.contains { $0.id == id } }

    /// The one way to change a date: the id may be the local one a page opened before the server answered, so it is resolved first and
    /// the change is queued under the id the date goes by now. False, with nothing changed, when the date is not on the schedule.
    @discardableResult
    func changeDate(_ id: String, _ change: (inout GroupDate) -> Void) -> Bool {
        let id = state.currentServiceID(id)
        var all = fullSchedule
        guard let i = all.firstIndex(where: { $0.id == id }) else { return false }
        let before = state.sundayBody(all[i])
        change(&all[i])
        let after = state.sundayBody(all[i])
        mutate { $0.noteDateEdit(of: id, from: before, to: after) }
        persist(all.sorted { $0.date < $1.date })
        return true
    }

    /// Whether the schedule holds a date the leader planned. A group with none shows one empty date to start from.
    var hasPlannedDate: Bool { !isSynced || (contentState.services ?? []).contains { $0.date >= Calendar.current.startOfDay(for: PLClock.now) } }

    /// Plans a new date and queues it for the server. The leader builds its setlist next.
    @discardableResult
    func planDate(kind: DateKind, date: Date, place: String, sets: [GigSet], assignments: [String: PersonKey]) -> GroupDate {
        var all = state.services ?? []
        let service = GroupDate(
            id: state.newServiceID(for: date), date: date, assignments: assignments, kind: kind,
            place: place.trimmingCharacters(in: .whitespacesAndNewlines), sets: sets)
        all.append(service)
        persist(all.sorted { $0.date < $1.date })
        if !assignments.isEmpty { enqueue(.roles(service.id)) }
        return service
    }

    /// Saves a date's kind, time, place and sets. A song in a set that is gone moves into the last set left. The server moves it too when it takes
    /// the sets, so the setlist is not sent: a phone that has not read another leader's publish would take it back from the team with its own copy.
    func updateDate(_ id: String, kind: DateKind, date: Date, place: String, sets: [GigSet]) {
        let id = state.currentServiceID(id)
        let changed = changeDate(id) {
            $0.kind = kind
            $0.date = date
            $0.place = place.trimmingCharacters(in: .whitespacesAndNewlines)
            $0.sets = sets
        }
        guard changed else { return }
        mutate { $0.keepSongsInSets(of: id) }
        enqueue(.sunday(id))
    }

    /// The most roles a group can have; the server takes the same.
    static let maxRoles = 20

    /// Adds one role to the group's list for every date. False when the name is empty, over 40 letters, already there or the list is full.
    @discardableResult func addRole(_ name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 40, parts.count < Self.maxRoles,
            !parts.contains(where: { $0.lowercased() == name.lowercased() })
        else { return false }
        setParts(parts + [name])
        return true
    }

    /// The leader's new list of parts for the whole group.
    func setParts(_ parts: [String]) {
        let shown = state.account?.church?.parts ?? []
        mutate {
            let heard = $0.sync?.outbox.contains(.parts) == true ? $0.sync?.partsHeard : shown
            $0.sync?.partsHeard = heard?.counting(from: shown, to: parts)
            if $0.account?.church != nil { $0.account?.church?.parts = parts } else { $0.localParts = parts }
        }
        if isSynced { enqueue(.parts) }
    }

    /// Where each of the date's lineup songs stands in its set, in lineup order; empty for a date with one set.
    func stagePlaces(for serviceID: String) -> [StagePlace] {
        let serviceID = contentState.currentServiceID(serviceID)
        // A passed date is stored but off the shown list, so its sets are read from the whole schedule.
        guard let service = fullSchedule.first(where: { $0.id == serviceID }), service.sets.count > 1 else { return [] }
        let entries = lineup(for: serviceID).entries.filter { song($0.songID) != nil }
        var places: [StagePlace] = []
        for set in 0..<service.setCount {
            let inSet = entries.filter { min($0.set ?? 0, service.setCount - 1) == set }
            for n in inSet.indices {
                places.append(StagePlace(set: set + 1, setName: service.setName(set), setCount: service.setCount, number: n + 1, count: inSet.count))
            }
        }
        return places
    }
}

/// A band with a gig and a rehearsal planned, for pictures and tests (`-plState band=1`).
extension Store {
    func startSampleBand() {
        let user = UserDTO(id: UUID(), displayName: me.name, ageConfirmed16: true)
        let church = GroupDTO(id: UUID(), name: "The Wanderers", country: "", ccliLicenceNumber: nil, role: .churchAdmin, kind: .band)
        mutate { $0.account = AccountSnapshot(user: user, church: church) }
        var calendar = Calendar.current
        calendar.timeZone = .current
        func at(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: days, to: PLClock.now) ?? PLClock.now
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        let gig = planDate(
            kind: .gig, date: at(3, 20, 30), place: "The Pavilion, Utrecht",
            sets: [GigSet(name: "Set 1", minutes: 45), GigSet(name: "Set 2", minutes: 40)], assignments: [:])
        _ = planDate(kind: .rehearsal, date: at(8, 19), place: "Studio 4", sets: [], assignments: [:])
        let ids = SampleGroup.lineup
        var lineup = Lineup()
        lineup.entries = ids.enumerated().map { LineupEntry(songID: $1, set: $0 < 3 ? 0 : 1) }
        saveLineup(lineup, for: gig.id, publish: false)
    }

    #if DEBUG
        /// `rehearsalSetlist=1`: the sample band's rehearsal, the date after the gig, gets a setlist of its own. Be Thou My Vision, which the gig
        /// plays as the library has it, is tried there in another key, tempo and time with a note for the band, so a date other than the first
        /// plays a song its own way. Run after `startSampleBand`.
        func seedRehearsalSetlist() {
            guard let rehearsal = services.first(where: { $0.kind == .rehearsal }) else { return }
            let vision = LineupEntry(songID: "vision", key: "E", bpm: 92, time: "6/8", note: "Try it in E for Lotte. Brushes all the way through.")
            saveLineup(Lineup(entries: [vision]), for: rehearsal.id, publish: false)
        }
    #endif
}
