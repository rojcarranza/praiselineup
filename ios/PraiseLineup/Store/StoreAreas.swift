import Domain
import Foundation

/// The areas the store's observed values are split into, so a write in one area redraws only the screens that read it (PLS-1091 item 6).
/// Each area's struct copies the fields of `SavedState` it covers; a field no struct copies is observed by nobody, so a new field is added to one.
/// church.json is unchanged: the areas are views of the one `SavedState` the file holds, and a group's rows are cut by area, each under the
/// group's id (`""` for the rows held while there is no group).
enum StoreArea: CaseIterable {
    /// Songs and Library: the person's own songs, each group's songs, the Songbook and catalog the server listed, and the switches that choose what lists show.
    case songs
    /// Dates and lineups: each group's schedule, setlists, events, away dates and what Home lists, and a Just me player's setlist.
    case lineups
    /// Groups and members: who is signed in, which groups they are in, who is in each, each group's feed and the session.
    case groups
    /// Ink and notes: this person's drawings and typed notes, and the team's shared ones.
    case inkNotes
    /// Practice: ready marks, team tempos and the Getting started cards.
    case practice
    /// Prefs: this person's settings on each song.
    case prefs
    /// Sync bookkeeping: what a sync round's end writes (`since`, `lastSyncedAt`, `removedSongsRead`, `plannedValuesRead`, `dateList`). Only
    /// Settings' sync line draws it, so a reader of `state` is not registered for this area: the end of a round redraws nothing else (PLS-567).
    /// The rest of the sync row is in `syncQueue`.
    case syncBookkeeping
    /// Sync queue: the outbox, conflicts, versions and the rest of a group's sync row. A screen that shows a pending count reads it through `state`.
    case syncQueue
}

/// A value kept for comparison only, so an area can hold sync types without naming them: Store is below Sync (docs/ARCHITECTURE.md, Folder order).
struct Snapshot: Equatable {
    private let value: Any
    private let same: (Any) -> Bool
    init<T: Equatable>(_ value: T) {
        self.value = value
        same = { ($0 as? T) == value }
    }
    static func == (a: Snapshot, b: Snapshot) -> Bool { a.same(b.value) }
}

/// The context every area carries: which group is open. The open group's rows are the ones a reader sees, so opening another changes every area.
private func rowsByGroup<T>(_ state: SavedState, _ pick: (GroupRows) -> T) -> [String: T] {
    var all = state.groups.mapValues { pick($0.rows) }
    all[""] = pick(state.looseRows)
    return all
}

struct SongsArea: Equatable {
    var open: UUID?
    var ownSongs: [Song] = []
    var deletedOwnSongs: [String: Date] = [:]
    var revisions: [String: [SongRevision]]?
    var showStarterSongs: Bool?
    var songbookPicks: [String] = []
    var libraryName: String?
    var libraryNameHintSeen = false
    var libraryLooks = LibraryLooks()
    var starterSongsUnsent: Bool?
    var starterSongsOwner: UUID?
    var groupSongs: [String: [Song]] = [:]
    var starters: [String: [Song]] = [:]
    var catalog: [String: [Song]] = [:]
    /// The Songbook songs a church's own copy replaced, which `song(_:)` skips in the bundled list.
    var adopted: [String: Set<String>] = [:]
    /// The id a song goes by now, once the server renamed the one made here (`currentSongID`).
    var renamedSongs: [String: [String: String]] = [:]
    /// The new songs the server refused, which Library marks Not sent.
    var refusedSongs: [String: [String: String]] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        ownSongs = s.ownSongs
        deletedOwnSongs = s.deletedOwnSongs
        revisions = s.revisions
        showStarterSongs = s.showStarterSongs
        songbookPicks = s.songbookPicks
        libraryName = s.libraryName
        libraryNameHintSeen = s.libraryNameHintSeen
        libraryLooks = s.libraryLooks
        starterSongsUnsent = s.starterSongsUnsent
        starterSongsOwner = s.starterSongsOwner
        groupSongs = rowsByGroup(s) { $0.songs }
        starters = rowsByGroup(s) { $0.sync?.starters ?? [] }
        catalog = rowsByGroup(s) { $0.sync?.catalog ?? [] }
        adopted = rowsByGroup(s) { $0.sync?.adopted ?? [] }
        renamedSongs = rowsByGroup(s) { $0.sync?.renamedSongs ?? [:] }
        refusedSongs = rowsByGroup(s) { $0.sync?.refusedSongs ?? [:] }
    }
}

struct LineupsArea: Equatable {
    var open: UUID?
    var setlist: PersonalSetlist?
    var myAway: MyAway = MyAway()
    var unsent = UnsentChanges()
    var groupUnsent: [String: UnsentChanges] = [:]
    var services: [String: [GroupDate]?] = [:]
    var lineups: [String: [String: Lineup]?] = [:]
    var dates: [String: [GroupDateSummary]] = [:]
    var cantMake: [String: Set<String>] = [:]
    var unavailable: [String: [String: [String]]] = [:]
    var away: [String: [String: [AwayRange]]] = [:]
    var renamedServices: [String: [String: String]] = [:]
    var removedServices: [String: Set<String>] = [:]
    /// The dates the server refused, which the screens mark Not sent.
    var refusedDates: [String: [String: String]] = [:]
    var events: [String: [GroupEvent]] = [:]
    var renamedEvents: [String: [String: String]] = [:]
    var removedEvents: [String: Set<String>] = [:]
    var eventsRead: [String: Bool] = [:]
    var legacySundayClientIDs: [String: [String: String]?] = [:]
    var legacyEventsTried: [String: Set<String>?] = [:]
    var legacyEventsLeaving: [String: [String: GroupEvent]?] = [:]
    var legacySundaysLeaving: [String: [String: GroupDate]?] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        setlist = s.setlist
        myAway = s.myAway
        unsent = s.unsent
        groupUnsent = rowsByGroup(s) { $0.sync?.unsent ?? UnsentChanges() }
        services = rowsByGroup(s) { $0.services }
        lineups = rowsByGroup(s) { $0.lineups }
        dates = s.groups.mapValues(\.dates)
        cantMake = rowsByGroup(s) { $0.sync?.cantMake ?? [] }
        unavailable = rowsByGroup(s) { $0.sync?.unavailable ?? [:] }
        away = rowsByGroup(s) { $0.sync?.away ?? [:] }
        renamedServices = rowsByGroup(s) { $0.sync?.renamedServices ?? [:] }
        removedServices = rowsByGroup(s) { $0.sync?.removedServices ?? [] }
        refusedDates = rowsByGroup(s) { $0.sync?.refusedDates ?? [:] }
        events = rowsByGroup(s) { $0.sync?.events ?? [] }
        renamedEvents = rowsByGroup(s) { $0.sync?.renamedEvents ?? [:] }
        removedEvents = rowsByGroup(s) { $0.sync?.removedEvents ?? [] }
        eventsRead = rowsByGroup(s) { $0.sync?.eventsRead ?? false }
        legacySundayClientIDs = rowsByGroup(s) { $0.sync?.legacySundayClientIDs }
        legacyEventsTried = rowsByGroup(s) { $0.sync?.legacyEventsTried }
        legacyEventsLeaving = rowsByGroup(s) { $0.sync?.legacyEventsLeaving }
        legacySundaysLeaving = rowsByGroup(s) { $0.sync?.legacySundaysLeaving }
    }
}

struct GroupsArea: Equatable {
    var open: UUID?
    var person: AccountSnapshot?
    var sessionState: Session?
    var justMe = false
    var plus: Bool?
    var memberName: String?
    var localParts: [String]?
    var membersByAccount: Bool?
    var churches: [String: GroupDTO] = [:]
    var teamIDs: [String: UUID?] = [:]
    var teamNames: [String: String?] = [:]
    var members: [String: [MemberDTO]] = [:]
    var inviteCodes: [String: String?] = [:]
    var owners: [String: UUID?] = [:]
    var team: [String: TeamState?] = [:]
    var dismissedAnnouncement: [String: String?] = [:]
    var people: [String: Snapshot] = [:]
    var reports: [String: Snapshot] = [:]
    /// Whether each group has a sync row, which with a church makes the person synced (`isSynced`).
    var synced: [String: Bool] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        person = s.person
        sessionState = s.sessionState
        justMe = s.justMe
        plus = s.plus
        memberName = s.memberName
        localParts = s.localParts
        membersByAccount = s.membersByAccount
        churches = s.groups.mapValues(\.church)
        teamIDs = s.groups.mapValues(\.teamID)
        teamNames = s.groups.mapValues(\.teamName)
        members = s.groups.mapValues(\.members)
        inviteCodes = s.groups.mapValues(\.inviteCode)
        owners = s.groups.mapValues(\.owner)
        team = rowsByGroup(s) { $0.team }
        dismissedAnnouncement = rowsByGroup(s) { $0.dismissedAnnouncement }
        people = rowsByGroup(s) { Snapshot($0.sync?.people ?? []) }
        reports = rowsByGroup(s) { Snapshot($0.sync?.reports ?? []) }
        synced = rowsByGroup(s) { $0.sync != nil }
    }
}

struct SyncQueueArea: Equatable {
    var open: UUID?
    /// The sync row with what the other areas hold taken out: the outbox, versions, conflicts and the rest.
    var rows: [String: Snapshot] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        rows = rowsByGroup(s) { rows in
            guard var sync = rows.sync else { return Snapshot(0) }
            sync.starters = []
            sync.catalog = []
            sync.adopted = []
            sync.renamedSongs = [:]
            sync.readyMarks = [:]
            sync.cantMake = []
            sync.unavailable = [:]
            sync.away = [:]
            sync.renamedServices = [:]
            sync.removedServices = []
            sync.dateList(.groupRead)
            sync.events = []
            sync.renamedEvents = [:]
            sync.removedEvents = []
            sync.eventsRead = false
            sync.legacySundayClientIDs = nil
            sync.legacyEventsTried = nil
            sync.legacyEventsLeaving = nil
            sync.legacySundaysLeaving = nil
            sync.people = []
            sync.reports = []
            sync.since = nil
            sync.lastSyncedAt = nil
            sync.removedSongsRead = false
            sync.plannedValuesRead = false
            return Snapshot(sync)
        }
    }
}

struct InkNotesArea: Equatable {
    var open: UUID?
    var ink: [String: [InkLayer]] = [:]
    var lineNotes: [String: [LineNote]] = [:]
    var sharedInk: [String: [String: [InkLayer]]] = [:]
    var sharedLineNotes: [String: [String: [LineNote]]] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        ink = s.ink
        lineNotes = s.lineNotes
        sharedInk = rowsByGroup(s) { $0.sharedInk }
        sharedLineNotes = rowsByGroup(s) { $0.sharedLineNotes }
    }
}

struct PracticeArea: Equatable {
    var open: UUID?
    var ready: Set<String>?
    var guide = GettingStartedState()
    var groupGuide: [String: GettingStartedState] = [:]
    var readyMarks: [String: ReadyMarks] = [:]
    var teamBpm: [String: [String: Int]] = [:]
    var othersReady: [String: [String: [String: Bool]]] = [:]
    var groupReady: [String: Set<String>?] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        ready = s.ready
        guide = s.guide
        groupGuide = s.groupGuide
        readyMarks = rowsByGroup(s) { $0.readyMarks }
        teamBpm = rowsByGroup(s) { $0.teamBpm }
        othersReady = rowsByGroup(s) { $0.sync?.readyMarks ?? [:] }
        groupReady = s.groups.mapValues(\.ready)
    }
}

struct PrefsArea: Equatable {
    var open: UUID?
    var prefs: [String: SongPrefs] = [:]
    var heldSettingsCounted = true
    var starterPrefsUnsent: Snapshot

    init() { starterPrefsUnsent = Snapshot(0) }
    init(_ s: SavedState) {
        open = s.openGroupID
        prefs = s.prefs
        heldSettingsCounted = s.heldSettingsCounted
        starterPrefsUnsent = Snapshot(s.starterPrefsUnsent)
    }
}

struct SyncBookkeepingArea: Equatable {
    struct Round: Equatable {
        var since: Date?
        var lastSyncedAt: Date?
        var removedSongsRead: Bool?
        var plannedValuesRead: Bool?
        var dateList: Snapshot
    }

    var open: UUID?
    var rounds: [String: Round] = [:]

    init() {}
    init(_ s: SavedState) {
        open = s.openGroupID
        rounds = rowsByGroup(s) {
            Round(
                since: $0.sync?.since, lastSyncedAt: $0.sync?.lastSyncedAt, removedSongsRead: $0.sync?.removedSongsRead,
                plannedValuesRead: $0.sync?.plannedValuesRead, dateList: Snapshot($0.sync?.dateList))
        }
    }
}
