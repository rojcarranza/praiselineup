import Foundation

/// The areas the store's observed values are split into, so a write in one area redraws only the screens that read it (PLS-1091 item 6).
/// Every stored field of `ChurchState`, `GroupRows`, `ParkedGroup` and `SyncState` belongs to exactly one area (`StoreArea.fieldAreas`).
/// church.json is unchanged: the areas are views of the one `ChurchState` the file holds, and a group's rows are cut by area, each under the
/// group's id (`""` for the rows held while there is no group).
enum StoreArea: CaseIterable {
    /// Songs and Library: the person's own songs, each group's songs, the Songbook and catalog the server listed, and the switches that choose what lists show.
    case songs
    /// Dates and lineups: each group's schedule, setlists, events, away dates and what Lineup lists, and a Just me player's setlist.
    case lineups
    /// Groups and members: who is signed in, which groups they are in, who is in each, each group's feed and the session.
    case groups
    /// Ink and notes: this person's drawings and typed notes, and the team's shared ones.
    case inkNotes
    /// Practice: ready marks, team tempos and the Getting started cards.
    case practice
    /// Prefs: this person's settings on each song.
    case prefs
    /// Sync bookkeeping: the outbox, conflicts, the versions and times a sync round keeps; no screen but Settings' sync line draws them.
    case syncBookkeeping
}

/// The context every area carries: which group is open. The open group's rows are the ones a reader sees, so opening another changes every area.
private func rowsByGroup<T>(_ state: ChurchState, _ pick: (GroupRows) -> T) -> [String: T] {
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
    var starterSongsUnsent: Bool?
    var groupSongs: [String: [Song]] = [:]
    var starters: [String: [Song]] = [:]
    var catalog: [String: [Song]] = [:]

    init() {}
    init(_ s: ChurchState) {
        open = s.openGroupID
        ownSongs = s.ownSongs
        deletedOwnSongs = s.deletedOwnSongs
        revisions = s.revisions
        showStarterSongs = s.showStarterSongs
        songbookPicks = s.songbookPicks
        libraryName = s.libraryName
        libraryNameHintSeen = s.libraryNameHintSeen
        starterSongsUnsent = s.starterSongsUnsent
        groupSongs = rowsByGroup(s) { $0.songs }
        starters = rowsByGroup(s) { $0.sync?.starters ?? [] }
        catalog = rowsByGroup(s) { $0.sync?.catalog ?? [] }
    }
}

struct LineupsArea: Equatable {
    var open: UUID?
    var setlist: PersonalSetlist?
    var myAway: MyAway = MyAway()
    var services: [String: [Service]?] = [:]
    var lineups: [String: [String: Lineup]?] = [:]
    var dates: [String: [GroupDate]] = [:]
    var cantMake: [String: Set<String>] = [:]
    var unavailable: [String: [String: [String]]] = [:]
    var away: [String: [String: [AwayRange]]] = [:]
    var renamedServices: [String: [String: String]] = [:]
    var removedServices: [String: Set<String>] = [:]
    var pastDatesRead: [String: Bool] = [:]
    var events: [String: [ChurchEvent]] = [:]
    var renamedEvents: [String: [String: String]] = [:]
    var removedEvents: [String: Set<String>] = [:]
    var eventsRead: [String: Bool] = [:]
    var legacySundayClientIDs: [String: [String: String]?] = [:]
    var legacyEventsTried: [String: Set<String>?] = [:]
    var legacyEventsLeaving: [String: [String: ChurchEvent]?] = [:]
    var legacySundaysLeaving: [String: [String: Service]?] = [:]

    init() {}
    init(_ s: ChurchState) {
        open = s.openGroupID
        setlist = s.setlist
        myAway = s.myAway
        services = rowsByGroup(s) { $0.services }
        lineups = rowsByGroup(s) { $0.lineups }
        dates = s.groups.mapValues(\.dates)
        cantMake = rowsByGroup(s) { $0.sync?.cantMake ?? [] }
        unavailable = rowsByGroup(s) { $0.sync?.unavailable ?? [:] }
        away = rowsByGroup(s) { $0.sync?.away ?? [:] }
        renamedServices = rowsByGroup(s) { $0.sync?.renamedServices ?? [:] }
        removedServices = rowsByGroup(s) { $0.sync?.removedServices ?? [] }
        pastDatesRead = rowsByGroup(s) { $0.sync?.pastDatesRead ?? false }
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
    var churches: [String: ChurchDTO] = [:]
    var teamIDs: [String: UUID?] = [:]
    var teamNames: [String: String?] = [:]
    var members: [String: [MemberDTO]] = [:]
    var inviteCodes: [String: String?] = [:]
    var owners: [String: UUID?] = [:]
    var team: [String: TeamState?] = [:]
    var dismissedAnnouncement: [String: String?] = [:]
    var people: [String: [PersonDTO]] = [:]
    var reports: [String: [ReportDTO]] = [:]

    init() {}
    init(_ s: ChurchState) {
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
        people = rowsByGroup(s) { $0.sync?.people ?? [] }
        reports = rowsByGroup(s) { $0.sync?.reports ?? [] }
    }
}

struct InkNotesArea: Equatable {
    var open: UUID?
    var ink: [String: [InkLayer]] = [:]
    var lineNotes: [String: [LineNote]] = [:]
    var sharedInk: [String: [String: [InkLayer]]] = [:]
    var sharedLineNotes: [String: [String: [LineNote]]] = [:]

    init() {}
    init(_ s: ChurchState) {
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
    init(_ s: ChurchState) {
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
    var starterPrefsUnsent: UnsentStarterPrefs?

    init() {}
    init(_ s: ChurchState) {
        open = s.openGroupID
        prefs = s.prefs
        starterPrefsUnsent = s.starterPrefsUnsent
    }
}

struct SyncBookkeepingArea: Equatable {
    var open: UUID?
    var rows: [String: SyncState?] = [:]

    init() {}
    /// The sync row of each group with what other areas hold taken out, so a round that only moves `since` or the outbox changes this area alone.
    init(_ s: ChurchState) {
        open = s.openGroupID
        rows = rowsByGroup(s) { rows in
            guard var sync = rows.sync else { return nil }
            sync.starters = []
            sync.catalog = []
            sync.readyMarks = [:]
            sync.cantMake = []
            sync.unavailable = [:]
            sync.away = [:]
            sync.renamedServices = [:]
            sync.removedServices = []
            sync.pastDatesRead = false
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
            return sync
        }
    }
}

extension StoreArea {
    /// Where each stored field of `ChurchState` and of the types it holds is kept. `StoreAreaTests` fails when a stored field is not listed,
    /// so a field added later is given an area before it compiles into a test run. nil: not observed (`focus` is only the length of one `inGroup` call).
    static let fieldAreas: [String: [String: StoreArea?]] = [
        "ChurchState": [
            "ownSongs": .songs, "deletedOwnSongs": .songs, "revisions": .songs, "showStarterSongs": .songs, "songbookPicks": .songs,
            "libraryName": .songs, "libraryNameHintSeen": .songs, "starterSongsUnsent": .songs,
            "setlist": .lineups, "myAway": .lineups,
            "person": .groups, "sessionState": .groups, "justMe": .groups, "plus": .groups, "memberName": .groups, "localParts": .groups,
            "membersByAccount": .groups, "openGroupID": .groups,
            "ink": .inkNotes, "lineNotes": .inkNotes,
            "ready": .practice, "guide": .practice, "groupGuide": .practice,
            "prefs": .prefs, "starterPrefsUnsent": .prefs,
            "groups": nil, "looseRows": nil, "focus": nil,
        ],
        "ParkedGroup": [
            "church": .groups, "teamID": .groups, "teamName": .groups, "members": .groups, "inviteCode": .groups, "owner": .groups,
            "rows": nil, "ready": .practice, "dates": .lineups,
        ],
        "GroupRows": [
            "songs": .songs, "services": .lineups, "lineups": .lineups, "readyMarks": .practice, "teamBpm": .practice,
            "dismissedAnnouncement": .groups, "team": .groups, "sync": nil, "sharedInk": .inkNotes, "sharedLineNotes": .inkNotes,
        ],
        "SyncState": [
            "starters": .songs, "catalog": .songs,
            "cantMake": .lineups, "unavailable": .lineups, "away": .lineups, "renamedServices": .lineups, "removedServices": .lineups,
            "pastDatesRead": .lineups, "events": .lineups, "renamedEvents": .lineups, "removedEvents": .lineups, "eventsRead": .lineups,
            "legacySundayClientIDs": .lineups, "legacyEventsTried": .lineups, "legacyEventsLeaving": .lineups, "legacySundaysLeaving": .lineups,
            "people": .groups, "reports": .groups,
            "readyMarks": .practice,
            "churchID": .syncBookkeeping, "since": .syncBookkeeping, "lastSyncedAt": .syncBookkeeping, "outbox": .syncBookkeeping,
            "songVersions": .syncBookkeeping, "conflicts": .syncBookkeeping, "adopted": .syncBookkeeping, "lastRefusal": .syncBookkeeping,
            "renamedSongs": .syncBookkeeping, "renamedPosts": .syncBookkeeping, "firstSaves": .syncBookkeeping,
            "legacySongClientIDs": .syncBookkeeping,
        ],
    ]
}
