import Domain
import Foundation

/// What screens and sync ask of the store that used to be read off `store.state`, each registering only the areas it reads (`StoreAreas.swift`),
/// so a screen is not redrawn by a write to an area it does not show.
extension Store {
    /// Who is signed in and which group is open.
    var session: Session { reading(.groups) { $0.session } }

    /// The id a date has now, once the server renamed the one made here.
    func currentServiceID(_ id: String) -> String { reading(.lineups) { $0.currentServiceID(id) } }

    /// Whether the open group's date with this id is published for the team to see.
    func teamSees(date id: String) -> Bool { reading(.lineups) { $0.services?.first { $0.id == id }?.lineup.teamSees == true } }

    /// The version of a group song the server last sent, which says whether a chart on screen is behind it.
    func songVersion(_ id: String) -> Int? { reading(.syncQueue) { $0.sync?.songVersions[id] } }

    /// The accounts of the open group's people who serve without the app and have since been linked to a member.
    var linkedPersonAccounts: Set<UUID> { reading(.groups) { Set(($0.sync?.people ?? []).compactMap(\.userID)) } }

    /// A group of this person's that is not open, with its rows, as sync last left it.
    func parkedGroup(_ id: UUID) -> ParkedGroup? {
        reading(.groups) { $0.visibleParked[id.uuidString] }
    }

    /// Whether any group other than the open one is on this phone, hidden ones too.
    var holdsParkedGroups: Bool { reading(.groups) { $0.parked.isEmpty == false } }

    /// Every member of every group that is not open.
    var parkedMembers: [MemberDTO] { reading(.groups) { $0.parked.values.flatMap(\.members) } }

    /// The songs of every group this person is in on the server, for the reminder that names them; nil when nobody is signed in to a group.
    var reminderSongs: [Song]? {
        reading(.songs, .groups, .practice) { $0.isSynced ? $0.library + $0.visibleParked.values.flatMap(\.songs) : nil }
    }
}

extension Store {
    /// The open group's date held under exactly this id (`service(_:)` also follows a renamed one).
    func savedService(_ id: String) -> GroupDate? { reading(.lineups) { $0.services?.first { $0.id == id } } }

    /// The server's words when it refused the open group's new date, or a new song of any group, which then stands on this phone alone, marked
    /// Not sent. Library lists the songs of the groups that are not open too.
    func refusal(ofDate id: String) -> String? { reading(.lineups) { $0.sync?.refusedDates[id] } }
    func refusal(ofSong id: String) -> String? {
        reading(.songs, .groups) { s in
            s.sync?.refusedSongs[id] ?? s.visibleParked.values.lazy.compactMap { $0.rows.sync?.refusedSongs[id] }.first
        }
    }

    /// A church event of the open group by id, or one deleted here that the server has not been told of yet.
    func eventToSend(_ id: String) -> GroupEvent? {
        reading(.lineups) { $0.sync?.events.first { $0.id == id } ?? $0.sync?.leavingEvent(id) }
    }

    /// The ids of up to eight published dates of the open group, from the cut-off on, that the server knows.
    func publishedServerDates(since cutoff: Date) -> [String] {
        reading(.lineups) { ($0.services ?? []).filter { $0.lineup.teamSees && $0.date >= cutoff && SavedState.isServerID($0.id) }.prefix(8).map(\.id) }
    }
}

extension Store {
    /// The name of a member of the open group, nil once they have left.
    func memberName(of userID: UUID) -> String? { reading(.groups) { $0.name(of: userID) } }

    /// The id a person who serves without the app has on the server, by name.
    func personID(of name: String) -> UUID? { reading(.groups) { $0.personID(of: name) } }

    /// The member a person who serves without the app has since been linked to, by name.
    func linkedMember(of name: String) -> UUID? { reading(.groups) { $0.linkedMember(of: name) } }
}

extension Store {
    /// The songs this phone lists, the open group's, this person's own and the starter songs, each with its owner (PRD screen 10).
    var openLibrarySongs: [LibrarySong] { reading(.songs, .groups, .practice) { _ in untracked { builtOpenLibrarySongs } } }

    /// Every song this person can see across all their groups, each with its owner (PRD screen 10).
    var librarySongs: [LibrarySong] { reading(.songs, .groups, .practice) { _ in untracked { builtLibrarySongs } } }

    /// Every group's coming dates, soonest first, each with its group (PRD screen 27).
    func lineupDates(now: Date = PLClock.now) -> [LineupDate] {
        reading(.lineups, .groups, .practice, .songs) { _ in untracked { builtLineupDates(now: now) } }
    }

    /// The dates before today, newest first, for Home's Earlier list; `perGroup` keeps only each group's latest few.
    func earlierDates(perGroup: Int? = nil, now: Date = PLClock.now) -> [LineupDate] {
        reading(.lineups, .groups, .practice, .songs) { _ in untracked { builtEarlierDates(perGroup: perGroup, now: now) } }
    }
}
