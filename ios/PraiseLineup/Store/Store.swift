import ChordKit
import Domain
import Foundation
import Observation

/// Everything the church keeps on this device: songs added here, each person's song settings, ready marks, team tempo changes,
/// the schedule, the leader's lineups and who this person is. A field a file from an earlier build may lack is a plain value that decodes
/// to its default (`init(from:)`); an optional is left only where nil says something an empty value cannot, and its comment says what.
struct SavedState: Codable {
    /// This person's own songs, the ones that belong to no group (`own == true`). A group's songs are in that group's `rows`.
    var ownSongs: [Song] = []
    /// Own songs deleted on this device, with when: Plus sync sends these so a deleted song does not come back from another device.
    var deletedOwnSongs: [String: Date] = [:]
    var prefs: [String: SongPrefs] = [:]
    /// The ready set from before marks were kept per date: read once at launch by `migrateLegacyReady` and then nil. Nothing writes it.
    var ready: Set<String>?
    /// Who this person is; nil until first run (Welcome and Join) says, when the sample leader stands in. An empty name is not nil: nil is the
    /// state before the person has said anything.
    var memberName: String?
    /// The versions of each song saved from the song editor, by song id.
    var revisions: [String: [SongRevision]]?
    /// The signed-in person as the server last said (piece 5); nil until signing in with Apple or Google. Its group fields stay empty here:
    /// the group's own are in `groups`, and `account` puts them back together.
    var person: AccountSnapshot?
    /// Who is signed in and which group is open (`Session`). Only `move(_:)` writes it; nil, as on a store saved before it existed, reads as `Session.derived`,
    /// which no stored `Session` can say.
    private(set) var sessionState: Session?
    /// True once this person chose Just me in first run (piece 1): no account, songs on this device only.
    var justMe = false
    /// Plus bought: lifts the 30 free songs of your own. Nothing sets it until the purchase piece.
    var plus: Bool?
    /// The setlist a Just me player practises and plays in stage mode.
    var setlist: PersonalSetlist?
    /// The Starter songs switch: nil or false hides the bundled songs (and the server's starter list) from every list but the ones picked
    /// (`songbookPicks`).
    var showStarterSongs: Bool?
    /// The Songbook songs this person picked into their lists while the Songbook switch is off (PLS-923, `FirstSongs`), as Songbook ids in
    /// the order picked; ids, not copies, so a correction to a Songbook song reaches it. Kept on this device only.
    var songbookPicks: [String] = []
    /// What this person calls the tab of their own songs (PLS-524); nil is "Mine". Kept on this device beside the songs.
    var libraryName: String?
    /// The one-time line under the Library tabs that says the tab can be renamed has been shown.
    var libraryNameHintSeen = false
    /// The icons and colours this person gave Mine, the catalog and the Songbook, and which of them the server has not heard yet.
    var libraryLooks = LibraryLooks()
    /// What the Getting started card on Practice remembers (PLS-435).
    var guide = GettingStartedState()
    /// What each group's Getting started card remembers on this device, by group id (PLS-442); the sample group's is under "sample".
    var groupGuide: [String: GettingStartedState] = [:]
    /// The switch was changed here and the server has not heard yet, so the server's answer must not overwrite it.
    var starterSongsUnsent: Bool?
    /// Whose choice the switch holds while nobody is signed in: the person who signed out. nil is a choice made with nobody signed in, which goes to
    /// the first account a Just me player signs in to (`handStarterSongs`).
    var starterSongsOwner: UUID?
    /// Every group this person is in, the open one too, by church id (PRD L, piece 8), each held the same way: who is in it and its rows.
    var groups: [String: ParkedGroup] = [:]
    /// Which group is open: a key of `groups`, nil while there is none. Moved only by `openGroup(_:)`, beside the decoder in this file.
    fileprivate(set) var openGroupID: UUID?
    /// The rows while there is no group: the sample church, Just me, and songs typed before a sign-in found a group. The first group to open takes them,
    /// but only until the file is read again: a song still here then becomes the person's own (`claimLooseSongs`).
    var looseRows = GroupRows()
    /// While `Store.inGroup` runs on a group that is not open, the id of that group: the one place the store's reads and writes
    /// go to instead of the open group. Never saved. Moved only by `focus(on:)`.
    fileprivate(set) var focus: UUID?
    /// This person's away dates (PLS-327), one list for every group they are in.
    var myAway = MyAway()
    /// This person's changes that wait (away days, own songs), and what each is counted from. A group's own are in its `SyncState`.
    var unsent = UnsentChanges()
    /// The starter songs the app carries whose settings this person changed here and the server has not taken yet, so its older copy does not
    /// overwrite them (`Store+StarterPrefs`). nil is none; the value has no empty form, since it names the person who changed them.
    var starterPrefsUnsent: UnsentStarterPrefs?
    /// The roles of a group with no signed-in church (the sample team, Just me), as a leader last changed them; nil is the kind's own list.
    var localParts: [String]?
    /// What this person drew on each song's chart, by song id (PLS-107); on a group's songs it goes to the server as song notes (PLS-110).
    var ink: [String: [InkLayer]] = [:]
    /// The typed notes this person put on each song's lines and section headings, by song id (PRD Q17); on a group's songs they go to the server as
    /// song notes.
    var lineNotes: [String: [LineNote]] = [:]
    /// Whether the members a store saved before PLS-587 named by name have been moved to their accounts (`keyMembersByAccount`), which
    /// happens once at launch. nil on a store saved before; a new store is moved, with nothing to move, at its first launch.
    var membersByAccount: Bool?
    /// Whether the settings held by a store saved before `SongPrefs.unsent` have been counted as unsent (`countHeldSettings`), which happens once
    /// at launch: counted again, settings the server has would go over newer ones. False only on a store saved before.
    var heldSettingsCounted = true
    /// The marks beside this file when it was written (`HeldMarks`), sorted; empty on a store saved before there were any.
    var marks: [String] = []
}

extension SavedState {
    /// The keys church.json has always had. A group's rows are saved the way they always were: the open group's beside the person's own
    /// fields, each other group under `parked` (TECH-SPEC section 6).
    enum CodingKeys: String, CodingKey {
        case customSongs, deletedOwnSongs, prefs, ready, readyByDate, teamBpm, services, memberName, dismissedAnnouncement, team, lineups, revisions
        case account, sessionState, sync, justMe, plus, setlist, showStarterSongs, songbookPicks, libraryName, libraryNameHintSeen, guide, groupGuide
        case starterSongsUnsent, parked, myAway, starterPrefsUnsent, localParts, ink, sharedInk, lineNotes, sharedLineNotes, membersByAccount
        case heldSettingsCounted, libraryLooks, starterSongsOwner, marks, unsent
    }

    /// Every key keeps its name. A key a file from an earlier build lacks reads as its default; the keys the app has always written stay required,
    /// so a file with one missing is still kept aside (`StoreFile.load`) rather than read as empty.
    /// A field added to `SavedState` must be read here and written in `encode(to:)`: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let customSongs = try c.decode([Song].self, forKey: .customSongs)
        deletedOwnSongs = try c.decode(.deletedOwnSongs, default: [:])
        prefs = try c.decode([String: SongPrefs].self, forKey: .prefs)
        ready = try c.decodeIfPresent(Set<String>.self, forKey: .ready)
        var rows = GroupRows(
            songs: customSongs.filter { $0.own != true }, services: try c.decodeIfPresent([GroupDate].self, forKey: .services),
            lineups: try c.decodeIfPresent([String: Lineup].self, forKey: .lineups), readyMarks: try c.decode(.readyByDate, default: ReadyMarks()),
            teamBpm: try c.decode([String: Int].self, forKey: .teamBpm),
            dismissedAnnouncement: try c.decodeIfPresent(String.self, forKey: .dismissedAnnouncement),
            team: try c.decodeIfPresent(TeamState.self, forKey: .team), sync: try c.decodeIfPresent(SyncState.self, forKey: .sync),
            sharedInk: try c.decode(.sharedInk, default: [:]), sharedLineNotes: try c.decode(.sharedLineNotes, default: [:]))
        ownSongs = customSongs.filter { $0.own == true }
        memberName = try c.decodeIfPresent(String.self, forKey: .memberName)
        revisions = try c.decodeIfPresent([String: [SongRevision]].self, forKey: .revisions)
        sessionState = try c.decodeIfPresent(Session.self, forKey: .sessionState)
        justMe = try c.decode(.justMe, default: false)
        plus = try c.decodeIfPresent(Bool.self, forKey: .plus)
        setlist = try c.decodeIfPresent(PersonalSetlist.self, forKey: .setlist)
        showStarterSongs = try c.decodeIfPresent(Bool.self, forKey: .showStarterSongs)
        songbookPicks = try c.decode(.songbookPicks, default: [])
        libraryName = try c.decodeIfPresent(String.self, forKey: .libraryName)
        libraryNameHintSeen = try c.decode(.libraryNameHintSeen, default: false)
        libraryLooks = try c.decode(.libraryLooks, default: LibraryLooks())
        guide = try c.decode(.guide, default: GettingStartedState())
        groupGuide = try c.decode(.groupGuide, default: [:])
        starterSongsUnsent = try c.decodeIfPresent(Bool.self, forKey: .starterSongsUnsent)
        starterSongsOwner = try c.decodeIfPresent(UUID.self, forKey: .starterSongsOwner)
        myAway = try c.decode(.myAway, default: MyAway())
        unsent = try c.decode(.unsent, default: UnsentChanges())
        // An older version kept on the list itself that a change of it waits, and what it is counted from (nothing: it only adds days).
        let legacy = try c.decodeIfPresent(LegacyMyAway.self, forKey: .myAway)
        if let legacy, legacy.unsent == true || (myAway.unread == true && legacy.heard != nil) {
            unsent.handle(.awayCounted(from: legacy.heard ?? []))
        }
        starterPrefsUnsent = try c.decodeIfPresent(UnsentStarterPrefs.self, forKey: .starterPrefsUnsent)
        localParts = try c.decodeIfPresent([String].self, forKey: .localParts)
        ink = try c.decode(.ink, default: [:])
        lineNotes = try c.decode(.lineNotes, default: [:])
        membersByAccount = try c.decodeIfPresent(Bool.self, forKey: .membersByAccount)
        heldSettingsCounted = try c.decode(.heldSettingsCounted, default: false)
        marks = try c.decode(.marks, default: [])

        groups = try c.decode(.parked, default: [:])
        let saved = try c.decodeIfPresent(AccountSnapshot.self, forKey: .account)
        if var account = saved {
            if let church = account.church {
                let key = church.id.uuidString
                var group = ParkedGroup(
                    church: church, teamID: account.teamID, teamName: account.teamName, members: account.members, inviteCode: account.inviteCode,
                    owner: account.user.id)
                group.rows = rows
                group.dates = groups[key]?.dates ?? []
                groups[key] = group
                openGroup(church.id)
                rows = GroupRows()
            }
            account.church = nil
            account.teamID = nil
            account.teamName = nil
            account.members = []
            account.inviteCode = nil
            person = account
        }
        looseRows = rows
        claimLooseSongs()
        // A file without the record is an older version's, which kept nothing of what the server holds of the own songs.
        if !c.contains(.unsent) { markOwnSongsUnheard() }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        let open = openGroupID.flatMap { groups[$0.uuidString] }
        let rows = open?.rows ?? looseRows
        try c.encode(ownSongs + rows.songs, forKey: .customSongs)
        try c.encode(deletedOwnSongs, forKey: .deletedOwnSongs)
        try c.encode(prefs, forKey: .prefs)
        try c.encodeIfPresent(ready, forKey: .ready)
        try c.encode(rows.readyMarks, forKey: .readyByDate)
        try c.encode(rows.teamBpm, forKey: .teamBpm)
        try c.encodeIfPresent(rows.services, forKey: .services)
        try c.encodeIfPresent(memberName, forKey: .memberName)
        try c.encodeIfPresent(rows.dismissedAnnouncement, forKey: .dismissedAnnouncement)
        try c.encodeIfPresent(rows.team, forKey: .team)
        try c.encodeIfPresent(rows.lineups, forKey: .lineups)
        try c.encodeIfPresent(revisions, forKey: .revisions)
        try c.encodeIfPresent(openAccount, forKey: .account)
        try c.encodeIfPresent(sessionState, forKey: .sessionState)
        try c.encodeIfPresent(rows.sync, forKey: .sync)
        try c.encode(justMe, forKey: .justMe)
        try c.encodeIfPresent(plus, forKey: .plus)
        try c.encodeIfPresent(setlist, forKey: .setlist)
        try c.encodeIfPresent(showStarterSongs, forKey: .showStarterSongs)
        try c.encode(songbookPicks, forKey: .songbookPicks)
        try c.encodeIfPresent(libraryName, forKey: .libraryName)
        try c.encode(libraryNameHintSeen, forKey: .libraryNameHintSeen)
        try c.encode(libraryLooks, forKey: .libraryLooks)
        try c.encode(guide, forKey: .guide)
        try c.encode(groupGuide, forKey: .groupGuide)
        try c.encodeIfPresent(starterSongsUnsent, forKey: .starterSongsUnsent)
        try c.encodeIfPresent(starterSongsOwner, forKey: .starterSongsOwner)
        try c.encode(groups.filter { $0.key != openGroupID?.uuidString }, forKey: .parked)
        try c.encode(myAway, forKey: .myAway)
        try c.encode(unsent, forKey: .unsent)
        try c.encodeIfPresent(starterPrefsUnsent, forKey: .starterPrefsUnsent)
        try c.encodeIfPresent(localParts, forKey: .localParts)
        try c.encode(ink, forKey: .ink)
        try c.encode(rows.sharedInk, forKey: .sharedInk)
        try c.encode(lineNotes, forKey: .lineNotes)
        try c.encode(rows.sharedLineNotes, forKey: .sharedLineNotes)
        try c.encodeIfPresent(membersByAccount, forKey: .membersByAccount)
        try c.encode(heldSettingsCounted, forKey: .heldSettingsCounted)
        try c.encode(marks, forKey: .marks)
    }
}

/// A Just me player's one setlist: a name and song ids in order.
struct PersonalSetlist: Codable, Hashable {
    var name = "My setlist"
    var songIDs: [String] = []
}

/// How many sync rounds have ended on this device. Separate from the state so that ending one redraws only the pages that read it.
@Observable
@MainActor
final class SyncStamp {
    var rounds = 0
}

/// The songs and settings, saved as JSON under Application Support. A test or screenshot run gives it its own folder.
@Observable
@MainActor
final class Store {
    /// What the church keeps, in one value. Not observed itself: the areas below are (`StoreAreas.swift`), refreshed after every write, so a
    /// screen reads through `state` (every area) or `reading(_:_:)` (the areas it names) and is told only about those.
    @ObservationIgnored private var held: SavedState
    private(set) var songsArea = SongsArea()
    private(set) var lineupsArea = LineupsArea()
    private(set) var groupsArea = GroupsArea()
    private(set) var inkNotesArea = InkNotesArea()
    private(set) var practiceArea = PracticeArea()
    private(set) var prefsArea = PrefsArea()
    private(set) var syncBookkeepingArea = SyncBookkeepingArea()
    private(set) var syncQueueArea = SyncQueueArea()

    /// Every area but sync bookkeeping: a read that names none of them is told about a write to any other, and not about the end of a sync
    /// round, which writes only the bookkeeping times (PLS-567). A read of those times names `.syncBookkeeping`.
    private(set) var state: SavedState {
        get {
            track(StoreArea.allCases.filter { $0 != .syncBookkeeping })
            return held
        }
        _modify {
            yield &held
            refreshAreas()
        }
    }

    /// The value for a read that shows content (songs, dates, groups, ready marks): it registers those four areas and not prefs, ink and notes or the
    /// sync queue, so a screen that reads only content is not redrawn by a write to those.
    var contentState: SavedState {
        track([.songs, .lineups, .groups, .practice])
        return held
    }

    /// Reads `body` against the store's value and registers only `areas` with the screen that is reading, so a write to another area does not redraw it.
    func reading<T>(_ areas: StoreArea..., body: (SavedState) -> T) -> T {
        track(areas)
        return body(held)
    }

    @ObservationIgnored private var untrackedDepth = 0

    /// Runs `body` so the reads it makes register nothing with the screen that is reading: for work that reads the whole state but whose
    /// answer the caller has already tied to the areas it depends on.
    func untracked<T>(_ body: () -> T) -> T {
        untrackedDepth += 1
        defer { untrackedDepth -= 1 }
        return body()
    }

    /// Moves when the songs, the groups or the practice area changes: what `library` was built from (`makeLibraryModel`, and the team tempos
    /// `listedSongs` applies). Library keeps its model while this stands, so typing a search or picking a tag reads it instead of building it (PLS-743).
    @ObservationIgnored private(set) var libraryRevision = 0
    @ObservationIgnored var libraryCache: (revision: Int, model: SongsReadModel)?
    /// The build that follows a write, so the model is ready by the time a screen asks for it (`buildLibraryAhead`).
    @ObservationIgnored private var libraryAhead: Task<Void, Never>?

    /// Builds the read model for the songs as they now are, on another thread, after the writes of this turn: each write cancels the build
    /// its turn queued before, and a build starts only for the last one, from the state as it is then. Only while a screen has read the model
    /// before, so a store nothing lists builds none. A read that comes first builds it itself, from the same function, so the answers do not
    /// depend on this having run (`SongsReadModelTests.testAModelBuiltAfterAWriteAnswersAsAColdOneDoes`).
    private func buildLibraryAhead() {
        guard libraryCache != nil else { return }
        libraryAhead?.cancel()
        libraryAhead = Task { [weak self] in
            await Task.yield()
            guard !Task.isCancelled, let self, self.libraryCache?.revision != self.libraryRevision else { return }
            let revision = self.libraryRevision
            let inputs = self.libraryInputs()
            let parts = await Task.detached(priority: .utility) { SongsModelBuild.parts(inputs) }.value
            guard revision == self.libraryRevision, self.libraryCache?.revision != revision else { return }
            let model = SongsReadModel(parts, after: self.libraryCache?.model)
            self.libraryCache = (revision, model)
            await model.warm()
        }
    }

    /// Waits for the build a write started, so a test or a caller that needs the model whole reads it after it.
    func libraryIsReady() async {
        await libraryAhead?.value
        await library.warm()
    }

    private func track(_ areas: [StoreArea]) {
        guard untrackedDepth == 0 else { return }
        for area in areas {
            switch area {
            case .songs: _ = songsArea
            case .lineups: _ = lineupsArea
            case .groups: _ = groupsArea
            case .inkNotes: _ = inkNotesArea
            case .practice: _ = practiceArea
            case .prefs: _ = prefsArea
            case .syncBookkeeping: _ = syncBookkeepingArea
            case .syncQueue: _ = syncQueueArea
            }
        }
    }

    /// Sets each area's observed value from the state, and only an area whose value changed, so only its readers are told. A write while
    /// `inGroup` runs on another group waits: `inGroup` refreshes once when it ends.
    private func refreshAreas() {
        guard held.focus == nil else { return }
        let songs = SongsArea(held)
        var libraryChanged = false
        if songs != songsArea {
            songsArea = songs
            libraryChanged = true
        }
        let lineups = LineupsArea(held)
        if lineups != lineupsArea { lineupsArea = lineups }
        let groups = GroupsArea(held)
        if groups != groupsArea {
            groupsArea = groups
            libraryChanged = true
        }
        let inkNotes = InkNotesArea(held)
        if inkNotes != inkNotesArea { inkNotesArea = inkNotes }
        let practice = PracticeArea(held)
        if practice != practiceArea {
            practiceArea = practice
            libraryChanged = true
        }
        let prefs = PrefsArea(held)
        if prefs != prefsArea { prefsArea = prefs }
        let bookkeeping = SyncBookkeepingArea(held)
        if bookkeeping != syncBookkeepingArea { syncBookkeepingArea = bookkeeping }
        let queue = SyncQueueArea(held)
        if queue != syncQueueArea { syncQueueArea = queue }
        if libraryChanged {
            libraryRevision &+= 1
            buildLibraryAhead()
        }
    }
    private let fileURL: URL?
    /// False while `church.json` was left in place unread at launch (`StoreFile.Load.leftInPlace`): no save may replace it, until Start over
    /// erases it (`eraseFiles`).
    @ObservationIgnored private var writesFile = true
    /// Where Listen's device-only picks live; a rename of a song's or date's id moves them (see DeviceKeys).
    @ObservationIgnored let listenDefaults: UserDefaults
    /// What a test launch changes about the store (`AppDependencies` sets it at start-up); empty for the app a person holds.
    @ObservationIgnored var launchOptions = StoreLaunchOptions()
    /// Called after a song's id changes, so a recording playing under the old id follows it.
    @ObservationIgnored var onSongRenamed: ((_ old: String, _ new: String) -> Void)?
    /// What was on each own song at its delete since the app opened, here or on the person's other device: an editor open on the song then can
    /// still save it as a new song, and `forgetSong` has left nothing under its id. In memory only, since that editor goes with the app.
    @ObservationIgnored var deletedMarkup: [String: SongMarkup] = [:]
    /// Called after this device is erased (`wipe`), so the choices and records kept outside the store forget themselves too (`DeviceErase`).
    @ObservationIgnored var onWiped: (() -> Void)?
    /// Called once the person the phone was theirs has left it: they signed out, started over, or somebody else signed in. The server ending
    /// their sign-in is no leave, and neither is losing a group.
    @ObservationIgnored var onPersonLeft: (() -> Void)?
    /// Moves each time a sync round ends, for the pages that show when it did; the one screen that reads it is the only one that redraws.
    let syncStamp = SyncStamp()
    /// Called after a change is queued for the server, so sync can send it soon.
    @ObservationIgnored var onOutboxChange: (() -> Void)?
    /// The library a new song goes to: the last one picked in Add to, or by the plus inside a library, or that a page making a song was opened
    /// for, which its save sets again. nil until then, and once more when Add song opens with no library named. Not saved.
    var addPick: AddTarget?
    /// Set by a Getting started step: the Library opens Add song when it next shows. Not saved.
    var pendingAddSong = false
    /// Set with it by a group's Getting started step: the group the new song goes to (nil: the person's own songs). Not saved.
    var pendingAddGroup: UUID?
    /// Set by a group's Getting started step: the Groups tab opens on Members when it next shows. Not saved.
    var pendingMembers = false
    /// The steps Undo and Redo take on the drawing, one InkSteps for each song, key, capo and view drawn in since the song page opened
    /// (PLS-461). Only keepInkSteps writes it; the rest of the app reads it through InkSteps.swift. Not saved, never sent.
    private(set) var inkSteps: [InkSteps.Place: InkSteps] = [:]

    /// The one write to inkSteps: keeps these steps under their place, or with nil forgets every place's steps (the song page closed).
    func keepInkSteps(_ steps: InkSteps?) {
        if let steps { inkSteps[steps.place] = steps } else { inkSteps = [:] }
    }

    /// The folder the church file lives in: the person's Application Support folder, or the launch's data root.
    nonisolated static let defaultDirectory: URL? = DataRoot.directory

    init(directory: URL? = Store.defaultDirectory, reset: Bool = false, listenDefaults: UserDefaults = DataRoot.defaults) {
        self.listenDefaults = listenDefaults
        fileURL = directory?.appendingPathComponent("church.json")
        if let dir = directory { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        heldMarks = fileURL.map(HeldMarks.init)
        if reset, let fileURL {
            heldMarks?.removeAll()
            try? FileManager.default.removeItem(at: fileURL)
        }
        switch fileURL.map({ StoreFile.load($0) }) ?? .missing {
        case .read(let saved):
            held = saved
            holders = held.holders
            held.forgetUnmarked(heldMarks?.made)
        case .missing:
            held = SavedState()
            eraseWasCutShort = heldMarks?.isInUse == true
        case .keptAside:
            held = SavedState()
            // The marks were the unreadable file's, and `StoreFile` took them off.
            heldMarks = fileURL.map(HeldMarks.init)
        case .leftInPlace:
            held = SavedState()
            writesFile = false
        }
        held.migrateLegacyReady()
        // The first-save values come first, so the person-key migration finds a deleted date's copy in one place.
        held.migrateLegacyFirstSaves()
        held.migrateUnmarkedNotes()
        held.keyMembersByAccount()
        if held.team == nil { held.team = TeamState(posts: SampleTeam.posts(now: PLClock.now)) }
        held.migrateLegacyAnnouncement()
        held.countHeldSettings()
        settleGuides()
        refreshAreas()
    }

    /// The marks beside church.json; nil for a store with no folder.
    @ObservationIgnored private var heldMarks: HeldMarks?
    /// Who the phone held at the last save.
    @ObservationIgnored private var holders: Set<String> = []
    /// Start over deleted church.json and the app was stopped before the rest was erased.
    @ObservationIgnored private(set) var eraseWasCutShort = false
    /// Runs as a group or a person leaves the phone, before church.json is saved without them, with what the phone still holds: the app forgets what
    /// it keeps about them outside the store (`DeviceErase.follow`).
    @ObservationIgnored var onLeft: ((HeldThings) -> Void)?

    /// Called once at launch, with `onWiped` and `onLeft` set: ends a leave or a Start over the app was stopped in, and says whether there was one.
    func finishLeaving() -> Bool {
        if eraseWasCutShort {
            eraseWasCutShort = false
            wipe()
            return true
        }
        let someoneLeft = !holders.isSubset(of: held.holders)
        // Groups with none open: the app was stopped after a leave was saved, or after a sign-in read the list of groups, and before one opened.
        if held.person != nil, held.openGroupID == nil, let next = groups.first { open(group: next.id) } else if someoneLeft { mutate { _ in } }
        return someoneLeft
    }

    /// Takes whoever left off the phone. Their marks go first, which ends their stay even when church.json cannot be saved.
    private func letGo(_ gone: Set<String>) {
        heldMarks?.remove(gone)
        // An earlier store file set aside unread cannot be told apart by group, so it leaves with a person.
        if let fileURL, gone.contains(where: { $0.hasPrefix("person-") }) { StoreFile.removeKeptCopies(beside: fileURL) }
        held.forgetMarksOfNoSong()
        onLeft?(held.heldThings)
    }

    /// Changes the state and saves it; the extensions in other files write through here. An own song the change leaves different is
    /// recorded as one that waits, unless the copy written is the server's (`isServersCopy`).
    func mutate(isServersCopy: Bool = false, _ change: (inout SavedState) -> Void) {
        // While `inGroup` runs on another group nothing observes the write: it tells the screens once, afterwards.
        let person = held.session.person
        let ownSongs = held.ownSongs
        change(&held)
        if !isServersCopy { held.recordOwnSongChanges(from: ownSongs) }
        wrote = true
        settleGuides()
        save()
        refreshAreas()
        if let person, held.session.person != person { onPersonLeft?() }
    }

    /// Writes `finished` on Just me's card (`group` nil) or on a group's; only `settleGuides` calls it, from `mutate` and the initialiser.
    func markGuideFinished(group: String?) {
        if let group {
            var all = state.groupGuide
            var g = all[group] ?? GettingStartedState()
            g.finished = true
            all[group] = g
            state.groupGuide = all
        } else {
            var g = state.guide
            g.finished = true
            state.guide = g
        }
    }

    /// Set by every write; `inGroup` saves and tells the screens only when its body wrote.
    @ObservationIgnored private var wrote = false

    /// Runs `body` against the group `id`, wherever it is: the store itself while the group is open, and for another group the store's reads
    /// and writes pointed at that group (`SavedState.focus`) for the length of this one call, never across an await, so nothing else
    /// sees it and a write lands in that group's rows. Answers nil when the group is not on this phone.
    @discardableResult
    func inGroup<T>(_ id: UUID, _ body: (Store) -> T) -> T? {
        if state.account?.church?.id == id { return body(self) }
        guard held.visibleParked[id.uuidString] != nil, held.focus == nil else { return nil }
        return focused(on: id, body)
    }

    /// Runs a save on a song in the group it belongs to while that group is hidden, since the server ended the sign-in under a page of the song.
    /// The save is made as the person the group is hidden for, so it waits in that group's queue for their next sign-in, and leaves the phone
    /// with the group when somebody else signs in. Answers nil, with nothing run, for any other song. Its answer never shows the group's words.
    @discardableResult
    func inEndedGroup<T>(ofSong id: String, openedIn opened: UUID? = nil, _ save: (Store) -> T) -> T? {
        guard held.focus == nil, let (group, person) = held.endedGroup(ofSong: id, openedIn: opened) else { return nil }
        return focused(on: group, as: person, save)
    }

    private func focused<T>(on id: UUID, as person: AccountSnapshot? = nil, _ body: (Store) -> T) -> T {
        held.focus(on: id)
        if let person { held.person = person }
        wrote = false
        let answer = body(self)
        // Before the save below: neither the file nor a screen may read somebody as signed in.
        if person != nil { held.person = nil }
        held.focus(on: nil)
        // A read leaves the rows and the file as they were; a write is saved once and announced once.
        if wrote {
            refreshAreas()
            save()
        }
        return answer
    }

    func save() {
        // A write while `inGroup` runs on another group is saved once, by `inGroup`, when it ends.
        if held.focus != nil {
            wrote = true
            return
        }
        guard writesFile else { return }
        let now = held.holders
        let gone = holders.subtracting(now)
        holders = now
        if !gone.isEmpty { letGo(gone) }
        guard let fileURL else { return }
        // Marks stand beside a file: without one they would say Start over was cut short.
        let hasFile = FileManager.default.fileExists(atPath: fileURL.path)
        if hasFile { heldMarks?.add(now) }
        write(to: fileURL)
        if !hasFile, FileManager.default.fileExists(atPath: fileURL.path) {
            heldMarks?.add(now)
            if !now.isEmpty { write(to: fileURL) }
        }
    }

    private func write(to fileURL: URL) {
        held.marks = holders.intersection(heldMarks?.made ?? []).sorted()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data: Data
        do {
            data = try encoder.encode(held)
        } catch {
            StoreFile.log.fault("church.json could not be encoded, nothing saved: \(PLLog.describe(error), privacy: .public)")
            return
        }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            StoreFile.log.error("church.json could not be written: \(PLLog.describe(error), privacy: .public)")
        }
    }

    /// Start over's part on disk. church.json goes first, which needs no free space, and nothing is saved until `rest` has erased all else; the marks
    /// go last. So a launch that finds the marks and no church.json knows the erase was cut short, and does it again (`finishLeaving`).
    func eraseFiles(thenErase rest: () -> Void) {
        writesFile = false
        if let fileURL {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                PLLog.attempt("Erasing the store's file", in: PLLog.store) { try FileManager.default.removeItem(at: fileURL) }
            }
            StoreFile.removeKeptCopies(beside: fileURL)
        }
        rest()
        heldMarks?.removeAll()
        holders = []
        writesFile = true
        // A file that would not go is written over.
        if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) { save() }
    }

    /// Somebody signs in: an earlier store file set aside unread that is not theirs leaves.
    func removeKeptCopies(notOf person: UUID) {
        guard let fileURL else { return }
        StoreFile.removeKeptCopies(beside: fileURL) { !StoreFile.mayBelong($0, to: person) }
    }

    // MARK: Songs

    /// The songs every list offers: starter songs while Starter songs is on, otherwise only the picked ones, then the songs added on this device.
    /// The read model holds them (`library`), listed once per write to the songs and not once per read.
    var songs: [Song] { library.listed }

    /// Finds any song by id, starter songs included, so a Sunday or setlist that uses one still plays it with the switch off. A parked group's songs too.
    func song(_ id: String) -> Song? { songStore.song(id) }

    /// A song of a group that is not open: it lives in that group's saved rows, not in this one's and not among the person's own.
    func isParkedSong(_ id: String) -> Bool { songStore.isParkedSong(id) }

    var showStarterSongs: Bool { contentState.showStarterSongs == true }

    /// The tab of the person's own songs is listed only while they have one that is not archived (PLS-524).
    var hasOwnSongs: Bool { library.hasOwnSongs }
    /// The name of that tab, as the person set it or "Mine" in the app's language. Always shown as it is, never translated again.
    /// A saved name that another tab has since taken, such as Church after joining one church, shows as "Mine" but is kept, and comes back once free (PLS-493).
    var libraryName: String {
        guard let name = contentState.libraryName, case .name = LibraryName.check(name, taken: libraryNamesTaken) else { return plLocalizedString("Mine") }
        return name
    }
    /// The names another tab already has, which the library's name may not take: All, Starter, every group's full and tab name, and with one
    /// group the Church or Band chip that sits beside it (PLS-493).
    var libraryNamesTaken: [String] {
        let groupTab = isJustMe || hasSeveralGroups ? [] : [words.libraryChip]
        return ["All", "Songbook", plLocalizedString("All"), plLocalizedString("Songbook")] + groupTab
            + groups.flatMap { [$0.church.name, tagName(of: $0.id)] }
    }
    /// Saves the name; the answer says why it was refused. Empty text goes back to "Mine".
    @discardableResult func setLibraryName(_ raw: String) -> LibraryName.Result {
        let result = LibraryName.check(raw, taken: libraryNamesTaken)
        if case .name(let name) = result {
            mutate {
                $0.libraryName = name
                $0.libraryNameHintSeen = true
            }
        }
        return result
    }

    /// Turns the switch on or off here. Made by a person the phone knows, the change stays marked unsent until the server has it.
    func setShowStarterSongs(_ on: Bool) {
        mutate {
            $0.showStarterSongs = on
            $0.starterSongsUnsent = $0.settingsOwner != nil ? true : nil
            $0.starterSongsOwner = nil
        }
    }

    /// The server's answer for the signed-in person wins, unless a change made here is still waiting to be sent.
    func adoptStarterSongs(from user: UserDTO) {
        guard state.starterSongsUnsent != true, launchOptions.forcedStarterSongs == nil, let on = user.showStarterSongs, on != showStarterSongs else { return }
        mutate { $0.showStarterSongs = on }
    }

    /// The server has the value that was sent. The mark clears only while the switch still holds it: an answer for an earlier flip leaves it.
    func starterSongsSent(_ on: Bool) { if state.showStarterSongs == on { mutate { $0.starterSongsUnsent = nil } } }
    var starterSongsUnsent: Bool { contentState.starterSongsUnsent == true }

    /// Saves a song. A new song of this person's own past the free limit is refused (PRD I, L); editing one always saves.
    @discardableResult
    func add(_ song: Song) -> Bool {
        var song = song
        let isNew = state.customSong(song.id) == nil
        if isNew {
            // An edit from a page that stayed open while another group opened: it goes to the group that holds the song.
            if song.own != true, let group = state.visibleParked.values.first(where: { $0.songs.contains { $0.id == song.id } })?.church.id {
                return inGroup(group) { $0.add(song) } ?? false
            }
            // Another song has this id, in a group hidden while the sign-in is ended, or of a group while this one is the person's own: under the
            // same id this one would keep that song from being sent.
            if state.holdsSong(song.id) { song.id = state.freeSongID(song.id) }
        }
        // The chosen group opens first, so the limit check reads the group the song goes to.
        if isNew, hasSeveralGroups, case .group(let id) = addTarget { open(group: id) }
        let mine = newSongIsMine
        if isNew, !canAddNewSong { return false }
        if isNew {
            song.own = mine ? true : nil
            song.addedAt = Date()
        } else {
            let existing = state.customSong(song.id)
            song.own = existing?.own
            song.addedAt = existing?.addedAt
        }
        if song.own == true { song.changedAt = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }
        let named = isNew ? [] : songsNamedByKey()
        // Through `mutate`, which refreshes the songs area: Library builds its list again after that change, and playing alone or
        // before sign-in no sync write follows the save to show it (issue #1000).
        mutate { state in
            if let old = state.song(song.id) { state.correctKeyName(from: old, to: song) }
            state.customSongs.removeAll { $0.id == song.id }
            state.customSongs.append(song)
        }
        if song.own != true { enqueue(.song(song.id)) }
        followKeyNames(from: named)
        sendMovedInk(song.id)
        return true
    }

    // MARK: Personal settings

    func prefs(_ id: String) -> SongPrefs { reading(.prefs) { $0.prefs[id] ?? SongPrefs() } }

    /// Changes this person's settings on a song. When one the server keeps changed, a group's song waits in the group's queue, and a starter
    /// song the app carries is marked unsent for the person, in every group and with none open.
    func update(_ id: String, _ change: (inout SongPrefs) -> Void) {
        var p = prefs(id)
        let before = p
        change(&p)
        p.noteChanges(since: before)
        state.prefs[id] = p
        let changed = p.unsent != before.unsent
        let starter = changed && state.isBundledStarter(id)
        if starter { state.markStarterPrefsUnsent(id) }
        save()
        if changed, SavedState.isServerID(id) { enqueue(.prefs(id), forSong: id) }
        if starter, state.isSynced { onOutboxChange?() }
    }

    /// Whether the song is marked ready for This Sunday, the one date a person marks from.
    func isReady(_ id: String) -> Bool { isReady(id, on: nextDate.id) }

    func isReady(_ id: String, on date: String) -> Bool { lineupStore.isReady(id, on: date) }

    /// Marks a song ready, or not, for This Sunday.
    func setReady(_ ready: Bool, for id: String) {
        if inEndedGroup(ofSong: id, { $0.setReady(ready, for: id) }) != nil { return }
        let date = nextDate.id
        state.readyEvent(ready ? .marked(date: date, song: id) : .unmarked(date: date, song: id))
        if ready { offerCanPlay(.ready, for: id) }
        save()
        if lineup(for: date).contains(id) { enqueue(.ready(date, id)) }
    }

    /// Offers Can play on the song page. The offer stays on this device and is not one of the settings sent to the server.
    func offerCanPlay(_ offer: CanPlayOffer, for id: String) {
        var p = prefs(id)
        guard p.progress == nil || p.progress == .learning else { return }
        p.canPlayOffer = offer
        state.prefs[id] = p
        save()
    }

    /// The person closed the offer without taking it.
    func dismissCanPlayOffer(for id: String) {
        guard var p = state.prefs[id], p.canPlayOffer != nil else { return }
        p.canPlayOffer = nil
        state.prefs[id] = p
        save()
    }

    // MARK: This Sunday, the team and the schedule

    /// Who is using this device (design: view as Leader or Member).
    var me: Member { groupStore.me }
    var isLeader: Bool { me.isLeader }

    func setMe(_ name: String) {
        state.memberName = name
        save()
    }

    /// The services in date order; the sample schedule until a leader changes it.
    var services: [GroupDate] { lineupStore.services }

    /// The next service: the first on the schedule.
    var nextDate: GroupDate { lineupStore.nextDate }

    /// The parts a date in this group can be filled with, in the group's order.
    var parts: [String] { groupStore.parts }

    func myRoles(in service: GroupDate) -> [String] { service.roles(of: me.key, in: parts) }

    /// The next service after this Sunday where this person plays.
    var nextServiceOfMine: GroupDate? { services.dropFirst().first { !myRoles(in: $0).isEmpty } }

    /// All of this Sunday's songs marked ready on this device.
    var readyForSunday: Bool { !lineup.isEmpty && lineup.allSatisfy { isReady($0.id) } }

    /// Whether a band member has marked the whole lineup ready: this person's own marks, the sample answer for the others.
    func isTeammateReady(_ member: Member) -> Bool {
        // With no songs there is nothing to be ready for, whatever the server or the sample answers.
        if lineup.isEmpty { return false }
        if member.key == me.key { return readyForSunday }
        return isSynced ? contentState.serverSaysReady(member.key) : SampleGroup.teammatesReady[member.name] ?? false
    }

    /// The leader's assign sheet: who plays what on one service.
    func assign(_ assignments: [String: PersonKey], to serviceID: String) {
        let id = state.currentServiceID(serviceID)
        guard changeDate(id, { $0.assignments = assignments }) else { return }
        enqueue(.roles(id))
    }

    /// Saves the schedule; a Sunday made here that the server has not heard of is queued to be created first.
    func persist(_ all: [GroupDate]) {
        state.services = all
        save()
        for service in all where isSynced && !SavedState.isServerID(service.id) { enqueue(.sunday(service.id)) }
    }

    /// Adds the Sunday after the last one on the schedule, with nothing assigned and no lineup yet.
    @discardableResult func addService() -> GroupDate {
        var all = fullSchedule
        let last = all.last?.date ?? GroupDate.sunday(year: 2026, month: 11, day: 1)
        let date = Calendar.current.date(byAdding: .day, value: 7, to: last) ?? last
        let service = GroupDate(id: state.newServiceID(for: date), date: date)
        all.append(service)
        persist(all)
        return service
    }

    /// Takes this person off this Sunday (the design's "scheduled: No" view): the leader's seat goes to Daniel, the rest to Sam.
    func unscheduleMeNextDate() {
        var assignments = nextDate.assignments
        for role in myRoles(in: nextDate) { assignments[role] = role == DateRole.leader.rawValue ? "Daniel Bakker" : "Sam Mulder" }
        assign(assignments, to: nextDate.id)
    }

    // MARK: Combine songs

    /// One section taken from a song, in the order the person chose.
    struct CombinePick: Hashable {
        var songID: String
        var sectionIndex: Int
    }

    /// Builds the combined song (design MergeScreen): sections from both songs in order, all in `key`, credits from both kept.
    /// The key a mix is played in: one of the two songs' keys. A key neither song has falls back to the first song's.
    static func combineKey(_ key: String, first: Song, second: Song) -> String { key == first.key || key == second.key ? key : first.key }

    static func combined(name: String, first: Song, second: Song, picks: [CombinePick], key: String, id: String = "mix-\(UUID().uuidString.prefix(8))") -> Song
    {
        // The same song may stand in both slots, and is then named once.
        let songs = first.id == second.id ? [first] : [first, second]
        var chart = ChordProSong()
        var sectionsOut: [ChartSectionModel] = []
        for pick in picks {
            guard let song = songs.first(where: { $0.id == pick.songID }) else { continue }
            let parsed = song.chart
            guard parsed.sections.indices.contains(pick.sectionIndex) else { continue }
            var section = parsed.sections[pick.sectionIndex]
            if let again = section.repeatTarget, let source = parsed.sections.first(where: { $0.label.map(ChartSectionModel.withoutCount) == again }) {
                section = source
            }
            let t = Transposition(from: KeyNames.note(song.key), to: KeyNames.note(key))
            sectionsOut.append(ChordPro.transposed(section, by: t))
        }
        chart.sections = sectionsOut
        let time = first.time == second.time ? first.time : first.time
        return Song(
            id: id, title: name, artist: songs.map(\.artist).joined(separator: " / "), key: key, time: time, bpm: first.bpm,
            starter: false, combined: true,
            credits: ["Combined from " + songs.map(\.title).joined(separator: " and ")] + first.credits + second.credits.filter { !first.credits.contains($0) },
            chordPro: ChordPro.write(chart), countInBars: first.countInBars)
    }
}

// MARK: The session

extension SavedState {
    /// Who is signed in and which group is open, as one value.
    var session: Session { sessionState ?? Session.derived(from: account) }

    /// The one place the session changes.
    mutating func move(_ event: Session.Event) { sessionState = session.after(event) }
}

extension SavedState {
    /// The one move of which group is open; `setAccount` and `forgetOpenGroup` make it, and the decoder sets it as the file is read.
    mutating func openGroup(_ id: UUID?) { openGroupID = id }

    /// The one move of the group `inGroup` points reads and writes at; nil puts them back on the open group.
    mutating func focus(on id: UUID?) { focus = id }
}

/// What an older version kept in `myAway` of a change that waited.
private struct LegacyMyAway: Decodable {
    var unsent: Bool?
    var heard: [AwayRange]?
}
