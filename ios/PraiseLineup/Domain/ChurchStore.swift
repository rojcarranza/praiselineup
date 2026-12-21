import Foundation
import Observation

/// What a person set on one song, kept on this device (PRD 6.1 C: key, capo, text size and lyrics-only are personal).
struct SongPrefs: Codable, Hashable {
    /// The key this person plays in; nil means the team key.
    var key: String?
    var capo = 0
    /// nil follows My part: vocals and drums start with lyrics only.
    var lyricsOnly: Bool?
    var showNotes = true
    /// The strip of chord diagrams above the chart.
    var showDiagrams = false
    /// Chords as Nashville numbers on this device (song page and stage mode).
    var nashville = false
    /// Fit to screen picks the size; A−/A+ turn it off and set `size` (tech spec 9).
    var fit = true
    var size: Int?
    /// 0 auto, 1 or 2.
    var columns = 0
    /// A personal practice tempo; nil means the team tempo.
    var practiceBpm: Int?
    var autoScroll = false
    /// The person's own choice for the chord light and the follow that goes with it (PLS-706 part 5); nil until they press the pill, so a song with
    /// timed chords is lit by default and a choice they made stays. `autoScroll` is kept so a pill pressed on before is still read as on.
    var light: Bool?
    /// This person's own marks on the team's chart (PLS-112): chords hidden, struck through or played as another; nil is none.
    var marks: [ChordMark]?
    /// Chords this person added over words of the team's chart (PLS-171); nil is none.
    var addedChords: [AddedChord]?
    /// The backing band on this song's click (PLS-489); `BandPrefs.on` false is off.
    var band = BandPrefs()
    /// One line about marks the team's change took away, shown once on the song page and kept on this device only.
    var markNotice: String?
    /// How well the person knows the song (PLS-975); nil is no mark. Private, sent only with their own settings.
    var progress: SongProgress?
    /// The song page's one-tap Can play offer, kept on this device only; read it through `shownOffer`.
    var canPlayOffer: CanPlayOffer?
}

extension SongPrefs {
    /// Every key keeps its name. A field added to `SongPrefs` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decodeIfPresent(String.self, forKey: .key)
        capo = try c.decode(Int.self, forKey: .capo)
        lyricsOnly = try c.decodeIfPresent(Bool.self, forKey: .lyricsOnly)
        showNotes = try c.decode(Bool.self, forKey: .showNotes)
        showDiagrams = try c.decode(.showDiagrams, default: false)
        nashville = try c.decode(.nashville, default: false)
        fit = try c.decode(Bool.self, forKey: .fit)
        size = try c.decodeIfPresent(Int.self, forKey: .size)
        columns = try c.decode(Int.self, forKey: .columns)
        practiceBpm = try c.decodeIfPresent(Int.self, forKey: .practiceBpm)
        autoScroll = try c.decode(Bool.self, forKey: .autoScroll)
        light = try c.decodeIfPresent(Bool.self, forKey: .light)
        marks = try c.decodeIfPresent([ChordMark].self, forKey: .marks)
        addedChords = try c.decodeIfPresent([AddedChord].self, forKey: .addedChords)
        band = try c.decode(.band, default: BandPrefs())
        markNotice = try c.decodeIfPresent(String.self, forKey: .markNotice)
        progress = try c.decodeIfPresent(SongProgress.self, forKey: .progress)
        canPlayOffer = try c.decodeIfPresent(CanPlayOffer.self, forKey: .canPlayOffer)
    }
}

extension Song {
    /// The key this person's chart of the song plays in, which the Key button, stage mode and the drawings name: their own key in the
    /// song's mode, else the song's key.
    func chartKey(_ prefs: SongPrefs) -> String { prefs.key.map { KeyNames.inMode($0, of: key) } ?? key }
}

extension SongPrefs {
    /// Whether the chord light and the chart's follow are on for a song: the person's choice, else on for a song whose chords all have timing
    /// (`ChordTimeline.isTimed`), else what Auto-scroll was set to before the choice existed.
    func lightOn(timed: Bool) -> Bool { light ?? (autoScroll || timed) }

    /// Plays the song in `key`, named in the song's mode. The song's own key is kept as none, so the chart follows the team when it changes key.
    mutating func choose(_ key: String, on song: Song) {
        let chosen = KeyNames.inMode(key, of: song.key)
        self.key = chosen == song.key ? nil : chosen
    }
}

/// Everything the church keeps on this device: songs added here, each person's song settings, ready marks, team tempo changes,
/// the schedule, the leader's lineups and who this person is. A field a file from an earlier build may lack is a plain value that decodes
/// to its default (`init(from:)`); an optional is left only where nil says something an empty value cannot, and its comment says what.
struct ChurchState: Codable {
    var customSongs: [Song] = []
    /// Own songs deleted on this device, with when: Plus sync sends these so a deleted song does not come back from another device.
    var deletedOwnSongs: [String: Date] = [:]
    var prefs: [String: SongPrefs] = [:]
    /// The ready set from before marks were kept per date: read once at launch by `migrateLegacyReady` and then nil. Nothing writes it.
    var ready: Set<String>?
    /// This person's ready marks for each date's song; read and moved through `ReadyMarks`.
    var readyByDate = ReadyMarks()
    var teamBpm: [String: Int] = [:]
    /// nil means the sample schedule, until a leader changes it.
    var services: [Service]?
    /// Who this person is; nil until first run (Welcome and Join) says, when the sample leader stands in. An empty name is not nil: nil is the
    /// state before the person has said anything.
    var memberName: String?
    /// The words of the announcement this person closed, from before closing was kept by post id: read once at launch by
    /// `migrateLegacyAnnouncement`, then nil. Nothing writes it.
    var dismissedAnnouncement: String?
    /// The team feed, seeded with the sample posts when the store is first made.
    var team: TeamState?
    /// The leader's lineups by service id (piece 6); nil means the sample lineup for this Sunday and none for the others.
    var lineups: [String: Lineup]?
    /// The versions of each song saved from the song editor, by song id.
    var revisions: [String: [SongRevision]]?
    /// The signed-in person and their church as the server last said (piece 5); nil until signing in with Apple or Google.
    var account: AccountSnapshot?
    /// Who is signed in and which group is open (`Session`). Only `move(_:)` writes it; nil, as on a store saved before it existed, reads as `Session.derived`,
    /// which no stored `Session` can say.
    private(set) var sessionState: Session?
    /// Where this device stands with the server for the signed-in church (piece 6); nil until there is a church.
    var sync: SyncState?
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
    /// What the Getting started card on Practice remembers (PLS-435).
    var guide = GettingStartedState()
    /// What each group's Getting started card remembers on this device, by group id (PLS-442); the sample group's is under "sample".
    var groupGuide: [String: GettingStartedState] = [:]
    /// The switch was changed here and the server has not heard yet, so the server's answer must not overwrite it.
    var starterSongsUnsent: Bool?
    /// The groups this person is in that are not open right now, by church id (PRD L, piece 8). The open group's rows live in the fields above;
    /// opening another parks them here and brings that group's back.
    var parked: [String: ParkedGroup] = [:]
    /// This person's away dates (PLS-327), one list for every group they are in.
    var myAway = MyAway()
    /// The starter songs the app carries whose settings this person changed here and the server has not taken yet, so its older copy does not
    /// overwrite them (`ChurchStore+StarterPrefs`). nil is none; the value has no empty form, since it names the person who changed them.
    var starterPrefsUnsent: UnsentStarterPrefs?
    /// The roles of a group with no signed-in church (the sample team, Just me), as a leader last changed them; nil is the kind's own list.
    var localParts: [String]?
    /// What this person drew on each song's chart, by song id (PLS-107); on a group's songs it goes to the server as song notes (PLS-110).
    var ink: [String: [InkLayer]] = [:]
    /// Teammates' drawings a leader shared with the team, by song id, as the server last sent them (PLS-110).
    var sharedInk: [String: [InkLayer]] = [:]
    /// The typed notes this person put on each song's lines and section headings, by song id (PRD Q17); on a group's songs they go to the server as
    /// song notes.
    var lineNotes: [String: [LineNote]] = [:]
    /// Teammates' notes a leader shared with the team, by song id, as the server last sent them.
    var sharedLineNotes: [String: [LineNote]] = [:]
    /// Whether the members a store saved before PLS-587 named by name have been moved to their accounts (`keyMembersByAccount`), which
    /// happens once at launch. nil on a store saved before; a new store is moved, with nothing to move, at its first launch.
    var membersByAccount: Bool?
}

extension ChurchState {
    /// Every key keeps its name. A key a file from an earlier build lacks reads as its default; the keys the app has always written stay required,
    /// so a file with one missing is still kept aside (`StoreFile.load`) rather than read as empty.
    /// A field added to `ChurchState` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        customSongs = try c.decode([Song].self, forKey: .customSongs)
        deletedOwnSongs = try c.decode(.deletedOwnSongs, default: [:])
        prefs = try c.decode([String: SongPrefs].self, forKey: .prefs)
        ready = try c.decodeIfPresent(Set<String>.self, forKey: .ready)
        readyByDate = try c.decode(.readyByDate, default: ReadyMarks())
        teamBpm = try c.decode([String: Int].self, forKey: .teamBpm)
        services = try c.decodeIfPresent([Service].self, forKey: .services)
        memberName = try c.decodeIfPresent(String.self, forKey: .memberName)
        dismissedAnnouncement = try c.decodeIfPresent(String.self, forKey: .dismissedAnnouncement)
        team = try c.decodeIfPresent(TeamState.self, forKey: .team)
        lineups = try c.decodeIfPresent([String: Lineup].self, forKey: .lineups)
        revisions = try c.decodeIfPresent([String: [SongRevision]].self, forKey: .revisions)
        account = try c.decodeIfPresent(AccountSnapshot.self, forKey: .account)
        sessionState = try c.decodeIfPresent(Session.self, forKey: .sessionState)
        sync = try c.decodeIfPresent(SyncState.self, forKey: .sync)
        justMe = try c.decode(.justMe, default: false)
        plus = try c.decodeIfPresent(Bool.self, forKey: .plus)
        setlist = try c.decodeIfPresent(PersonalSetlist.self, forKey: .setlist)
        showStarterSongs = try c.decodeIfPresent(Bool.self, forKey: .showStarterSongs)
        songbookPicks = try c.decode(.songbookPicks, default: [])
        libraryName = try c.decodeIfPresent(String.self, forKey: .libraryName)
        libraryNameHintSeen = try c.decode(.libraryNameHintSeen, default: false)
        guide = try c.decode(.guide, default: GettingStartedState())
        groupGuide = try c.decode(.groupGuide, default: [:])
        starterSongsUnsent = try c.decodeIfPresent(Bool.self, forKey: .starterSongsUnsent)
        parked = try c.decode(.parked, default: [:])
        myAway = try c.decode(.myAway, default: MyAway())
        starterPrefsUnsent = try c.decodeIfPresent(UnsentStarterPrefs.self, forKey: .starterPrefsUnsent)
        localParts = try c.decodeIfPresent([String].self, forKey: .localParts)
        ink = try c.decode(.ink, default: [:])
        sharedInk = try c.decode(.sharedInk, default: [:])
        lineNotes = try c.decode(.lineNotes, default: [:])
        sharedLineNotes = try c.decode(.sharedLineNotes, default: [:])
        membersByAccount = try c.decodeIfPresent(Bool.self, forKey: .membersByAccount)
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
final class ChurchStore {
    private(set) var state: ChurchState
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
    /// Called after this device is erased (`wipe`), so the choices and records kept outside the store forget themselves too (`DeviceErase`).
    @ObservationIgnored var onWiped: (() -> Void)?
    /// Moves each time a sync round ends, for the pages that show when it did; the one screen that reads it is the only one that redraws.
    let syncStamp = SyncStamp()
    /// Called after a change is queued for the server, so sync can send it soon.
    @ObservationIgnored var onOutboxChange: (() -> Void)?
    /// Where Add song puts the next new song (PRD L); not saved. Mine unless a leader picked one of their groups.
    var addTarget: AddTarget = .mine
    /// Set by a Getting started step: the Library opens Add song when it next shows. Not saved.
    var pendingAddSong = false
    /// Set with it by a group's Getting started step: the group the new song goes to (nil: the person's own songs). Not saved.
    var pendingAddGroup: UUID?
    /// Set by a group's Getting started step: the Team tab opens on Members when it next shows. Not saved.
    var pendingMembers = false
    /// The steps Undo and Redo take on the drawing, one InkSteps for each song, key, capo and view drawn in since the song page opened
    /// (PLS-461). Only keepInkSteps writes it; the rest of the app reads it through InkSteps.swift. Not saved, never sent.
    private(set) var inkSteps: [InkSteps.Place: InkSteps] = [:]

    /// The one write to inkSteps: keeps these steps under their place, or with nil forgets every place's steps (the song page closed).
    func keepInkSteps(_ steps: InkSteps?) {
        if let steps { inkSteps[steps.place] = steps } else { inkSteps = [:] }
    }

    nonisolated static let defaultDirectory: URL? = {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("PraiseLineup", isDirectory: true)
    }()

    init(directory: URL? = ChurchStore.defaultDirectory, reset: Bool = false, listenDefaults: UserDefaults = .standard) {
        self.listenDefaults = listenDefaults
        fileURL = directory?.appendingPathComponent("church.json")
        if let dir = directory { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        if reset, let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        switch fileURL.map({ StoreFile.load($0) }) ?? .missing {
        case .read(let saved):
            state = saved
        case .missing, .keptAside:
            state = ChurchState()
        case .leftInPlace:
            state = ChurchState()
            writesFile = false
        }
        state.migrateLegacyReady()
        // The first-save values come first, so the person-key migration finds a deleted date's copy in one place.
        state.migrateLegacyFirstSaves()
        state.keyMembersByAccount()
        if state.team == nil { state.team = TeamState(posts: SampleTeam.posts(now: PLClock.now)) }
        state.migrateLegacyAnnouncement()
        settleGuides()
    }

    /// Changes the state and saves it; the extensions in other files write through here.
    func mutate(_ change: (inout ChurchState) -> Void) {
        // While another group's rows stand in the open group's place nothing observes them: `inGroup` tells the screens once, afterwards.
        if rowsSwapped { change(&_state) } else { change(&state) }
        wrote = true
        libraryWrites &+= 1
        settleGuides()
        save()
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

    /// Counts the writes that can change what Library lists; `library` is built again when it moves. `mutateQuietly` does not move it, so
    /// it must never touch a song, a group or a setting a Library tab reads.
    @ObservationIgnored var libraryWrites = 0
    @ObservationIgnored var libraryCache: (writes: Int, model: LibraryModel)?
    /// Changes the state and saves it without telling the screens. For bookkeeping no screen draws, such as when the last sync ended: the state is
    /// one observed value, so a plain `mutate` redraws every screen that reads any of it, which froze the open screen for up to 1.6 s at the end of
    /// each sync round (PLS-567).
    func mutateQuietly(_ change: (inout ChurchState) -> Void) {
        change(&_state)
        wrote = true
        save()
    }

    /// True while another group's rows stand where the open group's are (`inGroup`): nothing is written to disk until they are back.
    @ObservationIgnored private var rowsSwapped = false
    /// Set by every write; `inGroup` saves and tells the screens only when its body wrote.
    @ObservationIgnored private var wrote = false

    /// Runs `body` against the group `id`, wherever it is: the store itself while the group is open, and for a parked group its own rows
    /// and account fields standing in the open group's place for the length of this one call, never across an await, so nothing else
    /// sees them and a write lands in that group's rows. Answers nil when the group is not on this phone.
    @discardableResult
    func inGroup<T>(_ id: UUID, _ body: (ChurchStore) -> T) -> T? {
        if state.account?.church?.id == id { return body(self) }
        guard state.visibleParked[id.uuidString] != nil, !rowsSwapped, _state.exchangeOpenGroup(with: id) else { return nil }
        rowsSwapped = true
        wrote = false
        let answer = body(self)
        _state.exchangeOpenGroup(with: id)
        rowsSwapped = false
        // A read leaves the rows and the file as they were; a write is saved once and announced once.
        if wrote {
            libraryWrites &+= 1
            withMutation(keyPath: \ChurchStore.state) {}
            save()
        }
        return answer
    }

    func save() {
        // A write while another group's rows stand here is saved once, by `inGroup`, when they are back.
        if rowsSwapped {
            wrote = true
            return
        }
        guard let fileURL, writesFile else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data: Data
        do {
            data = try encoder.encode(state)
        } catch {
            StoreFile.log.fault("church.json could not be encoded, nothing saved: \(StoreFile.describe(error), privacy: .public)")
            return
        }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            StoreFile.log.error("church.json could not be written: \(StoreFile.describe(error), privacy: .public)")
        }
    }

    /// Start over's part on disk, before the erased store is saved: the copies of earlier files kept aside, and a file left in place unread,
    /// hold the person's songs and marks too, so they go, and the store saves again.
    func eraseFiles() {
        guard let fileURL else { return }
        var gone = StoreFile.keptCopies(beside: fileURL)
        if !writesFile { gone.append(fileURL) }
        for file in gone {
            do { try FileManager.default.removeItem(at: file) } catch {
                StoreFile.log.error("Start over could not delete \(file.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        writesFile = true
    }

    // MARK: Songs

    /// The songs every list offers: starter songs while Starter songs is on, otherwise only the picked ones, then the songs added on this device.
    var songs: [Song] { state.listedSongs }

    /// Finds any song by id, starter songs included, so a Sunday or setlist that uses one still plays it with the switch off. A parked group's songs too.
    func song(_ id: String) -> Song? {
        state.song(id) ?? state.visibleParked.values.lazy.compactMap { $0.songs.first { $0.id == id } ?? $0.rows.sync?.catalog.first { $0.id == id } }.first
    }

    /// A song of a group that is not open: it lives in that group's saved rows, not in this one's and not among the person's own.
    func isParkedSong(_ id: String) -> Bool { state.song(id) == nil && song(id) != nil }

    var showStarterSongs: Bool { state.showStarterSongs == true }

    /// The tab of the person's own songs is listed only while they have one that is not archived (PLS-524).
    var hasOwnSongs: Bool { state.listedSongs.contains { $0.own == true } }
    /// The name of that tab, as the person set it or "Mine" in the app's language. Always shown as it is, never translated again.
    /// A saved name that another tab has since taken, such as Church after joining one church, shows as "Mine" but is kept, and comes back once free (PLS-493).
    var libraryName: String {
        guard let name = state.libraryName, case .name = LibraryName.check(name, taken: libraryNamesTaken) else { return plLocalizedString("Mine") }
        return name
    }
    /// The names another tab already has, which the library's name may not take: All, Starter, every group's full and tab name, and with one
    /// group the Church or Band tab that sits beside it (PLS-493).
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

    /// Turns the switch on or off here. Signed in, it stays marked unsent until the server has it.
    func setShowStarterSongs(_ on: Bool) {
        mutate {
            $0.showStarterSongs = on
            $0.starterSongsUnsent = $0.account != nil ? true : nil
        }
    }

    /// The server's answer for the signed-in person wins, unless a change made here is still waiting to be sent.
    func adoptStarterSongs(from user: UserDTO) {
        guard state.starterSongsUnsent != true, launchOptions.forcedStarterSongs == nil, let on = user.showStarterSongs, on != showStarterSongs else { return }
        mutate { $0.showStarterSongs = on }
    }

    /// A Just me player's sign-in: the switch they have on this device goes to the account instead of the account's value replacing it.
    func keepDeviceStarterSongs() { if state.showStarterSongs != nil { mutate { $0.starterSongsUnsent = true } } }

    /// The server has the value that was sent. The mark clears only while the switch still holds it: an answer for an earlier flip leaves it.
    func starterSongsSent(_ on: Bool) { if state.showStarterSongs == on { mutate { $0.starterSongsUnsent = nil } } }
    var starterSongsUnsent: Bool { state.starterSongsUnsent == true }

    /// Saves a song. A new song of this person's own past the free limit is refused (PRD I, L); editing one always saves.
    @discardableResult
    func add(_ song: Song) -> Bool {
        var song = song
        let isNew = !state.customSongs.contains { $0.id == song.id }
        // The chosen group opens first, so the limit check reads the group the song goes to.
        if isNew, hasSeveralGroups, case .group(let id) = addTarget { open(group: id) }
        let mine = newSongIsMine
        if isNew, !canAddNewSong { return false }
        if isNew {
            song.own = mine ? true : nil
            song.addedAt = Date()
        } else {
            let existing = state.customSongs.first { $0.id == song.id }
            song.own = existing?.own
            song.addedAt = existing?.addedAt
        }
        if song.own == true { song.changedAt = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }
        // Through `mutate`, which counts the write: Library builds its list again only after a counted write, and playing alone or
        // before sign-in no sync write follows the save to count it (issue #1000).
        mutate { state in
            state.customSongs.removeAll { $0.id == song.id }
            state.customSongs.append(song)
        }
        if song.own != true { enqueue(.song(song.id)) }
        return true
    }

    // MARK: Personal settings

    func prefs(_ id: String) -> SongPrefs { state.prefs[id] ?? SongPrefs() }

    /// Changes this person's settings on a song. On a group's song they wait in the group's queue; on a starter song the app carries they
    /// are marked unsent for the person, in every group, when a value the server keeps changed.
    func update(_ id: String, _ change: (inout SongPrefs) -> Void) {
        var p = prefs(id)
        let before = state.prefBody(p)
        change(&p)
        state.prefs[id] = p
        let starter = state.isSynced && state.isBundledStarter(id) && state.prefBody(p) != before
        if starter { state.markStarterPrefsUnsent(id) }
        save()
        if ChurchState.isServerID(id) { enqueue(.prefs(id), forSong: id) }
        if starter { onOutboxChange?() }
    }

    /// Whether the song is marked ready for This Sunday, the one date a person marks from.
    func isReady(_ id: String) -> Bool { isReady(id, on: thisSunday.id) }

    func isReady(_ id: String, on date: String) -> Bool { state.readyMarks.isReady(id, on: state.currentServiceID(date)) }

    /// Marks a song ready, or not, for This Sunday.
    func setReady(_ ready: Bool, for id: String) {
        let date = thisSunday.id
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
    var me: Member {
        if state.justMe, state.account?.church == nil {
            return Member(name: state.account?.user.displayName ?? state.memberName ?? String(localized: "You"), role: "Member")
        }
        if let account = state.account {
            return Member(
                name: account.user.displayName,
                role: account.church?.role.detail(in: kind, part: account.members.first { $0.userID == account.user.id }?.part) ?? "Member",
                key: account.church == nil ? nil : .account(account.user.id))
        }
        return SampleChurch.people.first { $0.name == state.memberName } ?? SampleChurch.people[0]
    }
    var isLeader: Bool { me.isLeader }

    func setMe(_ name: String) {
        state.memberName = name
        save()
    }

    /// The services in date order; the sample schedule until a leader changes it.
    var services: [Service] { state.serviceList() }

    /// The next service: the first on the schedule.
    var thisSunday: Service { services[0] }

    /// The parts a date in this group can be filled with, in the group's order.
    var parts: [String] { state.account?.church?.parts ?? state.localParts ?? kind.defaultParts }

    func myRoles(in service: Service) -> [String] { service.roles(of: me.key, in: parts) }

    /// The next service after this Sunday where this person plays.
    var nextServiceOfMine: Service? { services.dropFirst().first { !myRoles(in: $0).isEmpty } }

    /// All of this Sunday's songs marked ready on this device.
    var readyForSunday: Bool { !lineup.isEmpty && lineup.allSatisfy { isReady($0.id) } }

    /// Whether a band member has marked the whole lineup ready: this person's own marks, the sample answer for the others.
    func isTeammateReady(_ member: Member) -> Bool {
        if member.key == me.key { return readyForSunday }
        return isSynced ? state.serverSaysReady(member.key) : SampleChurch.teammatesReady[member.name] ?? false
    }

    /// The leader's assign sheet: who plays what on one service.
    func assign(_ assignments: [String: PersonKey], to serviceID: String) {
        let id = state.currentServiceID(serviceID)
        guard changeDate(id, { $0.assignments = assignments }) else { return }
        enqueue(.roles(id))
    }

    /// Saves the schedule; a Sunday made here that the server has not heard of is queued to be created first.
    func persist(_ all: [Service]) {
        state.services = all
        save()
        for service in all where isSynced && !ChurchState.isServerID(service.id) { enqueue(.sunday(service.id)) }
    }

    /// Adds the Sunday after the last one on the schedule, with nothing assigned and no lineup yet.
    @discardableResult func addService() -> Service {
        var all = fullSchedule
        let last = all.last?.date ?? Service.sunday(year: 2026, month: 11, day: 1)
        let date = Calendar.current.date(byAdding: .day, value: 7, to: last) ?? last
        let service = Service(id: "s-\(Int(date.timeIntervalSince1970))", date: date)
        all.append(service)
        persist(all)
        return service
    }

    /// Takes this person off this Sunday (the design's "scheduled: No" view): the leader's seat goes to Daniel, the rest to Sam.
    func unscheduleMeThisSunday() {
        var assignments = thisSunday.assignments
        for role in myRoles(in: thisSunday) { assignments[role] = role == ServiceRole.leader.rawValue ? "Daniel Bakker" : "Sam Mulder" }
        assign(assignments, to: thisSunday.id)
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
        let songs = [first.id: first, second.id: second]
        var chart = ChordProSong()
        var sectionsOut: [ChartSectionModel] = []
        for pick in picks {
            guard let song = songs[pick.songID] else { continue }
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
            id: id, title: name, artist: [first.artist, second.artist].joined(separator: " / "), key: key, time: time, bpm: first.bpm,
            starter: false, combined: true,
            credits: ["Combined from \(first.title) and \(second.title)"] + first.credits + second.credits.filter { !first.credits.contains($0) },
            chordPro: ChordPro.write(chart), countInBars: first.countInBars)
    }
}

// MARK: The session

extension ChurchState {
    /// Who is signed in and which group is open, as one value.
    var session: Session { sessionState ?? Session.derived(from: account) }

    /// The one place the session changes.
    mutating func move(_ event: Session.Event) { sessionState = session.after(event) }
}
