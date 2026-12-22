import Foundation

// The area stores: each answers the reads of one part of the church's state and registers only the areas it reads (`StoreAreas.swift`), so a
// screen that asks `store.isJustMe`, `store.song(_:)` or `store.thisSunday` is redrawn by a write to those areas and by no other (PLS-1091
// item 6). `ChurchStore` keeps the methods screens call and hands each to its store, so callers do not change.

/// Who the person is and which groups they are in (VISION: "A person is in any number of groups").
@MainActor struct GroupStore {
    unowned let store: ChurchStore

    /// Playing alone: Just me, with no church on the server.
    var isJustMe: Bool { store.reading(.groups) { $0.justMe && $0.account?.church == nil } }

    var account: AccountSnapshot? { store.reading(.groups) { $0.account } }

    /// Whether this device keeps a church that lives on the server.
    var isSynced: Bool { store.reading(.groups) { $0.isSynced } }

    var churchName: String { store.reading(.groups) { $0.account?.church?.name ?? SampleChurch.churchName } }

    var teamName: String {
        store.reading(.groups) { $0.account?.church == nil ? SampleChurch.teamName : $0.account?.teamName ?? SampleChurch.teamName }
    }

    /// The parts a date in this group can be filled with, in the group's order.
    var parts: [String] { store.reading(.groups) { $0.account?.church?.parts ?? $0.localParts ?? ($0.account?.church?.kind ?? .church).defaultParts } }

    var kind: GroupKind { store.reading(.groups) { $0.account?.church?.kind ?? .church } }

    /// Who is using this device (design: view as Leader or Member).
    var me: Member {
        store.reading(.groups) { s in
            if s.justMe, s.account?.church == nil {
                return Member(name: s.account?.user.displayName ?? s.memberName ?? String(localized: "You"), role: "Member")
            }
            if let account = s.account {
                return Member(
                    name: account.user.displayName,
                    role: account.church?.role.detail(in: account.church?.kind ?? .church, part: account.members.first { $0.userID == account.user.id }?.part)
                        ?? "Member",
                    key: account.church == nil ? nil : .account(account.user.id))
            }
            return SampleChurch.people.first { $0.name == s.memberName } ?? SampleChurch.people[0]
        }
    }
}

/// The songs of the person's own, of every group they are in, and the Songbook and catalog the server listed (VISION: "its songs, dates and feed").
@MainActor struct SongStore {
    unowned let store: ChurchStore

    /// Finds any song by id, starter songs included, so a Sunday or setlist that uses one still plays it with the switch off. A parked group's songs too.
    func song(_ id: String) -> Song? {
        store.reading(.songs, .groups, .practice) { s in
            s.song(id) ?? s.visibleParked.values.lazy.compactMap { $0.songs.first { $0.id == id } ?? $0.rows.sync?.catalog.first { $0.id == id } }.first
        }
    }

    /// The id a song goes by now: the chart can open just before the song's first save is answered, and the answer renames it.
    func currentSongID(_ id: String) -> String { store.reading(.songs, .groups, .practice) { $0.currentSongID(id) } }

    /// Whether this person may delete the song: their own, or a group song when they lead the group. Starter songs and a parked group's songs never.
    func canRemove(_ id: String) -> Bool {
        let leader = store.isLeader
        return store.reading(.songs, .groups) { s in
            guard let song = s.customSongs.first(where: { $0.id == id }) else { return false }
            return store.canRemove(song, leader: leader)
        }
    }

    /// A song of a group that is not open: it lives in that group's saved rows, not in this one's and not among the person's own.
    func isParkedSong(_ id: String) -> Bool { store.reading(.songs, .groups, .practice) { $0.song(id) == nil } && song(id) != nil }
}

/// The dates and lineups of the open group (VISION: "one Lineup lists every group's dates, soonest first").
@MainActor struct LineupStore {
    unowned let store: ChurchStore

    /// The services in date order; the sample schedule until a leader changes it.
    var services: [Service] { store.reading(.lineups, .groups) { $0.serviceList() } }

    /// The next service: the first on the schedule.
    var thisSunday: Service { services[0] }

    /// The lineup saved for a service: the sample lineup for this Sunday until the leader changes it, none for other Sundays.
    func lineup(for serviceID: String) -> Lineup { store.reading(.lineups, .groups) { $0.lineup(for: serviceID) } }

    /// Whether a date's lineup or the Just me setlist plays the song, so deleting it archives it instead.
    func isUsed(_ id: String) -> Bool { store.reading(.lineups, .groups) { $0.isUsed(id) } }

    /// Whether the song is marked ready for the date: the person's own mark on it.
    func isReady(_ id: String, on date: String) -> Bool {
        store.reading(.practice, .lineups, .groups) { $0.readyMarks.isReady(id, on: $0.currentServiceID(date)) }
    }

    /// One date by the id a page was opened with, which follows the date to the server's id.
    func service(_ id: String) -> Service? {
        store.reading(.lineups, .groups) { s in
            if case .here(let service) = s.lookup(id) { return service }
            return nil
        }
    }
}

extension ChurchStore {
    var groupStore: GroupStore { GroupStore(store: self) }
    var songStore: SongStore { SongStore(store: self) }
    var lineupStore: LineupStore { LineupStore(store: self) }
}
