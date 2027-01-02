import Domain
import Foundation

// The server's shapes for songs, Sundays, ready marks and the feed (backend openapi + docs/TECH-SPEC.md 3b and 3c).

struct SongBody: Codable, Equatable {
    var title: String
    var artist: String?
    var writers: String?
    var copyright: String
    var publisher: String?
    var ccliSongNumber: String?
    var source: String?
    var chordpro: String
    var key: String
    var tempo: Int?
    var timeSignature: String?
    var stageNote: String?
    var feel: String?
    var countIn: Bool?
    /// Set when a song a lineup uses is taken out of the library: the server hides it and the lineup keeps playing it.
    var archived: Bool?
    var baseVersion: Int?
    /// A new song's first save only: the key that says a send repeated after a timeout or a kill is the same save (`SyncState.firstSaves`).
    var clientID: String?

    /// The server's copy once it took this body: it trims the words and fills in what a body leaves out. Its id and version are the server's
    /// to give, so they mean nothing here.
    var kept: SongDTO {
        func words(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        return SongDTO(
            id: UUID(), starter: false, title: words(title), artist: words(artist), writers: words(writers), copyright: words(copyright),
            publisher: words(publisher), ccliSongNumber: ccliSongNumber, chordpro: chordpro, key: key, tempo: tempo, timeSignature: timeSignature ?? "4/4",
            stageNote: stageNote ?? "", feel: feel ?? "", countIn: countIn ?? true, archived: archived ?? false, version: 0)
    }

    /// Whether the server's copy says what this body says.
    func isSaved(in dto: SongDTO) -> Bool {
        let kept = kept
        return kept.title == dto.title && kept.artist == dto.artist && kept.writers == dto.writers && kept.copyright == dto.copyright
            && kept.publisher == dto.publisher && kept.ccliSongNumber == dto.ccliSongNumber && kept.chordpro == dto.chordpro && kept.key == dto.key
            && kept.tempo == dto.tempo && kept.timeSignature == dto.timeSignature && kept.stageNote == dto.stageNote && kept.feel == dto.feel
            && kept.countIn == dto.countIn
    }

    /// Whether the server's copy can be what this save left there: the same words, and the same place in or out of the library.
    func made(_ dto: SongDTO) -> Bool { isSaved(in: dto) && (archived ?? false) == dto.archived }
}

struct SongDTO: Codable, Hashable {
    var id: UUID
    var starter: Bool
    var title: String
    var artist: String
    var writers: String
    var copyright: String
    var publisher: String
    var ccliSongNumber: String?
    var chordpro: String
    var key: String
    var tempo: Int?
    var timeSignature: String
    var stageNote: String
    var feel: String
    var countIn: Bool
    var archived: Bool
    var version: Int
    var deletedAt: Date?
    /// Only on a song of the licensed catalog (`GET churches/{id}/catalog-songs`): who the owner licensed it from, and when the licence ends.
    var licensor: String?
    var licensedUntil: Date?
    /// When the server first saved the song. Servers that do not send it yet leave it nil.
    var createdAt: Date?
}

/// One saved version of a song (`GET churches/{id}/songs/{songID}/revisions`): the chart as the server kept it on that save.
struct RevisionDTO: Decodable, Hashable {
    var version: Int
    var chordpro: String
    var authorID: UUID?
    var savedAt: Date?
}

/// What asking the server for a song's versions answered.
enum ServerVersions: Equatable {
    case list([SongRevision])
    case notOnServer
    case unreachable
}

/// Answer to a stale `baseVersion`: the server's copy.
struct SongConflictDTO: Decodable { var server: SongDTO }

/// A save of a person's settings on a song. It carries every setting but the last four, whether or not it was changed here, and names the ones
/// that were.
struct PrefBody: Encodable, Equatable {
    /// The settings that were changed here, by the names below (`KeptSetting.fields`). The server writes these alone, and one that is named
    /// and left out takes its default. A server from before this list ignores it and writes whatever it is sent.
    var changed: [String]
    var viewKey: String?
    /// On a song of the licensed catalog: the version of it whose key name `viewKey` counts from (`SavedState+CatalogKeys`).
    var songVersion: Int?
    var capo: Int?
    var lyricsOnly: Bool?
    var textSize: Int?
    var fitOn: Bool?
    var columns: String?
    var showNotes: Bool?
    var practiceTempo: Int?
    /// This person's chord marks (PLS-112); the server keeps the saved ones when it is left out, so an empty list is sent to clear them and
    /// nothing is sent when they were not changed here (`SongPrefs.unsent`).
    var chordMarks: [ChordMark]?
    /// This person's added chords (PLS-171), left out as `chordMarks` is; a server that does not know the field ignores it.
    var addedChords: [AddedChord]?
    /// The diagram strip switch; a server that does not know the field ignores it.
    var showDiagrams: Bool?
    /// The person's progress mark (PLS-975), "" for a clear so it reaches their other devices, and left out as `chordMarks` is; a server that does not know the field ignores it.
    var progress: String?
}

extension SongPrefs.KeptSetting {
    /// The setting's names in `PrefBody`.
    var fields: [String] {
        switch self {
        case .key: ["viewKey"]
        case .textSize: ["textSize", "fitOn"]
        case .practiceBpm: ["practiceTempo"]
        case .marks: ["chordMarks"]
        case .capo, .lyricsOnly, .columns, .showNotes, .showDiagrams, .progress, .addedChords: [rawValue]
        }
    }
}

struct PrefDTO: Codable, Hashable {
    var songID: UUID
    var viewKey: String?
    var capo: Int
    var lyricsOnly: Bool
    /// Whether the person chose `lyricsOnly`, which is false also when they never did; missing from a server that does not keep that yet.
    var lyricsOnlyChosen: Bool?
    var textSize: Int?
    var fitOn: Bool
    var columns: String
    var showNotes: Bool
    var practiceTempo: Int?
    /// Missing from a server that does not keep marks yet; the device's marks then stay as they are.
    var chordMarks: [ChordMark]?
    /// Missing from a server that does not keep added chords yet; the device's then stay as they are.
    var addedChords: [AddedChord]?
    /// Missing from a server that does not keep the switch yet; the device's then stays as it is.
    var showDiagrams: Bool?
    /// Left out while no device has sent a mark, and by a server from before progress marks; the device's mark then stays as it is.
    var progress: String?
}

/// A person's settings for one of the starter songs the app carries itself (`PUT me/starter-prefs/{id}`, and `starterPrefs` in `/changes`).
/// The server holds no row for those songs, so it names the song by the app's own id for it, such as `holy`. The settings are `PrefDTO`'s.
struct StarterPrefDTO: Codable, Hashable {
    var songID: String
    var viewKey: String?
    var capo: Int
    var lyricsOnly: Bool
    /// Whether the person chose `lyricsOnly`, which is false also when they never did; missing from a server that does not keep that yet.
    var lyricsOnlyChosen: Bool?
    var textSize: Int?
    var fitOn: Bool
    var columns: String
    var showNotes: Bool
    var practiceTempo: Int?
    var chordMarks: [ChordMark]?
    var addedChords: [AddedChord]?
    var showDiagrams: Bool?
    var progress: String?
}

/// The settings a person keeps on a song as the server sends them, the same for a group's song (`PrefDTO`) and for a starter song the app
/// carries (`StarterPrefDTO`), so one function applies both.
protocol SongPrefValues {
    var viewKey: String? { get }
    var capo: Int { get }
    var lyricsOnly: Bool { get }
    var lyricsOnlyChosen: Bool? { get }
    var textSize: Int? { get }
    var fitOn: Bool { get }
    var columns: String { get }
    var showNotes: Bool { get }
    var practiceTempo: Int? { get }
    var chordMarks: [ChordMark]? { get }
    var addedChords: [AddedChord]? { get }
    var showDiagrams: Bool? { get }
    var progress: String? { get }
}

extension PrefDTO: SongPrefValues {}
extension StarterPrefDTO: SongPrefValues {}

struct DateBody: Codable {
    var teamID: UUID?
    var serviceAt: Date?
    var title: String?
    var notes: String?
    var scriptNote: String?
    var kind: String?
    var place: String?
    var sets: [SetBody]?
    /// A new Sunday's first save only: the key that says a send repeated after a timeout or a kill is the same save (`SyncState.firstSaves`).
    var clientID: String?

    /// The words in which this body differs from `other`. A request drops the part of a second a time has, so times are compared without it.
    func words(otherThan other: DateBody) -> Set<DateWord> {
        func second(_ date: Date?) -> TimeInterval? { date?.timeIntervalSince1970.rounded(.down) }
        var words: Set<DateWord> = []
        if (notes ?? "") != (other.notes ?? "") { words.insert(.link) }
        if (scriptNote ?? "") != (other.scriptNote ?? "") { words.insert(.scriptNote) }
        if kind != other.kind { words.insert(.kind) }
        if second(serviceAt) != second(other.serviceAt) { words.insert(.time) }
        if (place ?? "") != (other.place ?? "") { words.insert(.place) }
        if (sets ?? []) != (other.sets ?? []) { words.insert(.sets) }
        return words
    }
}

extension DateBody {
    /// What the server's copy of a date says, to compare with the phone's.
    init(_ dto: DateDTO) {
        self.init(serviceAt: dto.serviceAt, notes: dto.notes, scriptNote: dto.scriptNote, kind: dto.kind, place: dto.place, sets: dto.sets)
    }
}

/// The words of a date a leader edits and `DateBody` sends. The setlist and the parts go on their own.
enum DateWord: String, Codable, CaseIterable { case link, scriptNote, kind, time, place, sets }

/// A change to a date on the server: the words edited here, out of the date as it stood when the change was built. The server leaves a word it is
/// not sent as it is, so a phone that has not read another leader's change to the others puts nothing back.
struct DateChange {
    var words: Set<DateWord>
    var date: DateBody

    var body: DateBody {
        var body = date
        if !words.contains(.link) { body.notes = nil }
        if !words.contains(.scriptNote) { body.scriptNote = nil }
        if !words.contains(.kind) { body.kind = nil }
        if !words.contains(.time) { body.serviceAt = nil }
        if !words.contains(.place) { body.place = nil }
        if !words.contains(.sets) { body.sets = nil }
        return body
    }
}

struct SetBody: Codable, Hashable {
    var name: String
    var minutes: Int
}

struct LineupSongBody: Codable {
    var id: UUID?
    var songID: UUID
    var setIndex: Int?
    var key: String?
    /// On a song of the licensed catalog: the version of it whose key name `key` counts from (`SavedState+CatalogKeys`).
    var songVersion: Int?
    var tempo: Int?
    var timeSignature: String?
    var notes: String?
}

struct LineupBody: Codable {
    var songs: [LineupSongBody]
    /// True for a save of a setlist the phone still holds as published (`SetlistPhase.keepsPublishedOnSend`). Without it, a save that changes a
    /// published setlist makes it a draft on the server until a leader publishes again. Left out (nil) otherwise.
    var keepPublished: Bool?
}

struct LineupSongDTO: Codable, Hashable {
    var id: UUID
    var songID: UUID
    var position: Int
    /// Which set the song is in, from 0. A server from before sets has none.
    var setIndex: Int
    var key: String
    var tempo: Int?
    var timeSignature: String
    var notes: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        songID = try c.decode(UUID.self, forKey: .songID)
        position = try c.decode(Int.self, forKey: .position)
        setIndex = try c.decodeIfPresent(Int.self, forKey: .setIndex) ?? 0
        key = try c.decode(String.self, forKey: .key)
        tempo = try c.decodeIfPresent(Int.self, forKey: .tempo)
        timeSignature = try c.decode(String.self, forKey: .timeSignature)
        notes = try c.decode(String.self, forKey: .notes)
    }
}

/// One part on a date, held by a member (`userID`) or by a person without the app (`personID`); exactly one is sent.
/// `personName` only comes back on a read, so a phone that has not yet synced the person still shows the name.
struct RoleAssignmentDTO: Codable, Hashable {
    var userID: UUID?
    var personID: UUID?
    var personName: String?
    var roleName: String
}

/// Someone who serves without the app (`GET churches/{id}/people`). `userID` is set once a leader has linked them to a member.
struct PersonDTO: Codable, Hashable {
    var id: UUID
    var displayName: String
    var userID: UUID?
    var updatedAt: Date?
    var deletedAt: Date?
}

/// `clientID` names one add, so a repeat of it is the same person; a rename sends none, and an older server ignores it.
struct PersonBody: Encodable {
    var displayName: String
    var clientID: UUID?
}
struct LinkPersonBody: Encodable { var userID: UUID }

struct RolesBody: Encodable { var roles: [RoleAssignmentDTO] }

struct DateDTO: Codable, Hashable {
    var id: UUID
    var teamID: UUID
    var serviceAt: Date
    var title: String
    var notes: String
    var scriptNote: String
    var kind: String
    var place: String
    var sets: [SetBody]
    var publishedAt: Date?
    /// When the date was first published; with `publishedAt` empty it means a leader's edit waits to be published again. A server from before this field sends none.
    var firstPublishedAt: Date?
    /// The caller's own can't make it answer on this date (PLS-545), so a second phone or a reinstall shows it. A server from before this field sends none.
    var cantMake: Bool?
    var songs: [LineupSongDTO]
    var roles: [RoleAssignmentDTO]
    /// In whole seconds, so one equal to the time of the last read may be from after it.
    var updatedAt: Date?
    var deletedAt: Date?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        teamID = try c.decode(UUID.self, forKey: .teamID)
        serviceAt = try c.decode(Date.self, forKey: .serviceAt)
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decode(String.self, forKey: .notes)
        scriptNote = try c.decode(String.self, forKey: .scriptNote)
        // A server from before gigs sends none of these: every date it holds is a service.
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "service"
        place = try c.decodeIfPresent(String.self, forKey: .place) ?? ""
        sets = try c.decodeIfPresent([SetBody].self, forKey: .sets) ?? []
        publishedAt = try c.decodeIfPresent(Date.self, forKey: .publishedAt)
        firstPublishedAt = try c.decodeIfPresent(Date.self, forKey: .firstPublishedAt)
        cantMake = try c.decodeIfPresent(Bool.self, forKey: .cantMake)
        songs = try c.decode([LineupSongDTO].self, forKey: .songs)
        roles = try c.decode([RoleAssignmentDTO].self, forKey: .roles)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
    }
}

struct TempoBody: Encodable { var tempo: Int }

struct KeyBody: Codable {
    var key: String
    /// On a song of the licensed catalog: the version of it whose key name `key` counts from (`SavedState+CatalogKeys`).
    var songVersion: Int?
}

/// A song note (`POST churches/{id}/songs/{songID}/notes`, `PATCH churches/{id}/notes/{noteID}`): a drawing's body is an
/// `InkLayer` as JSON (`InkLayer.noteBody`), a typed note's body is its text, with its section and line. The server keeps a note private to its author; a leader may share one that names a lineup song.
struct NoteBody: Encodable {
    var lineupSongID: UUID?
    /// Where a typed note stands (the server keeps them from the first send); a drawing sends neither.
    var sectionIndex: Int?
    var lineIndex: Int?
    var body: String?
    var shared: Bool?
}

struct NoteDTO: Codable, Hashable {
    var id: UUID
    var songID: UUID
    var lineupSongID: UUID?
    /// nil on a tombstone: a note unshared, deleted or moved out of reach, sent with no body so a copy held here leaves.
    var authorID: UUID?
    var sectionIndex: Int?
    var lineIndex: Int?
    var body: String
    var shared: Bool
    var updatedAt: Date?
    var deletedAt: Date?

    /// Whether this is the server saying the note is gone for the reader.
    var isGone: Bool { deletedAt != nil || authorID == nil }
}

struct ReadyDTO: Codable, Hashable {
    var lineupSongID: UUID
    var userID: UUID
    var ready: Bool
}

/// One person who cannot make a published date: `GET sundays/{id}/unavailable`, which only leaders may read.
struct UnavailableDTO: Codable, Hashable {
    var userID: UUID
    var createdAt: Date?
}

/// `PUT me/away`: this person's whole list of away ranges (PLS-327), of which the server writes what differs from `from`, or all without it.
struct AwayBody: Encodable {
    var dates: [AwayRange]
    var from: [AwayRange]?
}

/// One away range of a member of the group: `GET churches/{id}/away`, which only leaders and church admins may read.
struct MemberAwayDTO: Codable, Hashable {
    var userID: UUID
    var startsOn: String
    var endsOn: String
}

/// `GET churches/{id}/changes`: everything that changed since the last `serverTime`, deletions included.
struct ChangesDTO: Decodable {
    var serverTime: Date
    var songs: [SongDTO]
    var prefs: [PrefDTO]
    /// This person's settings on the starter songs the app carries, the same in every group; a server from before them sends none.
    var starterPrefs: [StarterPrefDTO]?
    var sundays: [DateDTO]
    var readyMarks: [ReadyDTO]
    /// Own notes and the ones shared with this person's teams, drawings among them; tombstones for the ones gone.
    var notes: [NoteDTO]?
    /// A server from before people without the app sends none.
    var people: [PersonDTO]?
    /// The church's events, deleted ones with empty words; a band's is always empty, and a server from before church events sends none.
    var events: [GroupEventDTO]?
}

/// `clientID` is the post's id on this device: sent again after a kill mid-send, the server answers with the post it already has.
struct PostBody: Encodable {
    var kind: String
    var body: String
    var clientID: String?
}
struct ReportPostBody: Encodable { var reason: String? }

struct PostDTO: Codable, Hashable {
    var id: UUID
    var teamID: UUID
    var kind: String
    var authorID: UUID
    var authorName: String
    var body: String
    var verse: String?
    var pinned: Bool
    var createdAt: Date?
}

struct BlockDTO: Codable, Hashable {
    var userID: UUID
    var displayName: String
}

/// One open report on a post of the group (`GET churches/{id}/reports`, leaders only), with the post's words as the server keeps them.
/// One person reporting one post is one report, so a post two people reported comes twice.
struct ReportDTO: Codable, Hashable {
    var id: UUID
    var postID: UUID
    var postKind: String
    var postBody: String
    /// The author or a leader removed the post since: nothing is left to decide.
    var postRemoved: Bool
    var authorName: String
    var createdAt: Date?
}

/// `PATCH churches/{id}/reports/{reportID}`: the leader read the report; `resolved` is the only status it takes.
struct ResolveReportBody: Encodable { var status = "resolved" }

// MARK: What the app keeps

/// One change made on this device that the server has not heard yet. Each names the thing that changed, not its content: when it is
/// sent, the body is built from the store as it is then, so two edits to the same thing go as one and never in the wrong order.
enum OutboxOp: Codable, Hashable {
    case song(String)
    case prefs(String)
    /// A Sunday's date, script note and reference link; creates it on the server first if it is new.
    case sunday(String)
    case lineup(String)
    case roles(String)
    case publish(String)
    /// "Save for team" on a lineup song: the Sunday, then the song.
    case tempo(String, String)
    /// A leader's "For the team" key on a lineup song: the Sunday, then the song.
    case key(String, String)
    /// A ready mark: the Sunday, then the song.
    case ready(String, String)
    case post(String)
    /// The group's list of parts, as a leader last edited it.
    case parts
    /// A Pray tap and a Keep switch from before posts became generic, still in an outbox saved then: dropped unsent (PLS-7).
    case praying(String)
    case keep(String)
    case removePost(String)
    /// A date a leader removed: its server id, sent as a delete. Queued so a pull cannot bring the date back before it is sent.
    case removeService(String)
    case report(String)
    /// A teammate blocked or unblocked: a member by account; a name only in an outbox saved before PLS-587, which the store moves to the account.
    case block(PersonKey)
    /// The drawings on a song, sent as song notes, one a layer (PLS-110).
    case ink(String)
    /// The typed notes on a song's lines, sent as song notes, one a note.
    case lineNote(String)
    /// A group song a leader deleted: sent as a delete; a song a lineup on another device still uses is archived instead.
    case removeSong(String)
    /// This person told the leader they cannot make a published date, or took that back: the Sunday. Sent as the state it ended in.
    case cantMake(String)
    /// A leader decided on a reported post (Keep or Remove): the server's report id, sent as resolved.
    case resolveReport(String)
    /// A church event a leader added or changed, by its id here (a local id until the server has it): created first if it is new.
    case event(String)
    /// A church event a leader deleted: its id, sent as a delete. Queued so a pull cannot bring the event back before it is sent.
    case removeEvent(String)
    /// A leader's stage mode ended on a published date: its server id and the run that ended (`LiveRun`), sent as a delete of that run's live
    /// position, so followers stop following. An app from before the runs had names saved it with none.
    /// Queued so it survives no network and a relaunch; a new run on the date takes it back (PLS-492 change 25).
    case liveEnd(String, run: String?)

    /// The song a change is of, or of what a person keeps for themselves on it.
    var songKept: String? {
        switch self {
        case .song(let id), .prefs(let id), .ink(let id), .lineNote(let id): id
        default: nil
        }
    }

    /// False for a post removed or reported: made while out of the group it is let go, and the post shows again once the person is back
    /// (`Store.rejoined`). What is added or changed waits for that. Another removal, a settled report and the end of a live set take the 404 as
    /// done where they are sent, so this is not asked of them.
    var waitsWhileOutOfGroup: Bool {
        switch self {
        case .removePost, .report: false
        default: true
        }
    }
}

/// One run of stage mode, as a leader's positions and the end of their set both name it: an end that is slow on its way must not end the set
/// of the run after it. `name` is nil only for an end an app from before the names queued.
struct LiveRun: Equatable, Sendable {
    var name: String?

    static func new() -> LiveRun { LiveRun(name: UUID().uuidString) }
}

/// My version and the server's, kept side by side until the person picks one (tech spec 6: "your version or theirs").
/// `after(_:)` is the one place a move of this question is decided; `SyncState.record`, `songDeleted` and `choose` are the only writers of the list.
struct SongConflict: Codable, Hashable, Identifiable {
    var mine: Song
    var theirs: Song
    /// The version of the server's copy the person was shown: Use mine is sent as a change on it.
    var theirsVersion: Int
    /// The chord marks and added chords the person has on `mine`. Theirs is in the library while the question is up, so the song's own are
    /// matched to that one meanwhile.
    var myChords: MyChords
    private(set) var standing: State
    var id: String { mine.id }
    var state: State { standing }

    init(mine: Song, theirs: Song, theirsVersion: Int, myChords: MyChords = MyChords()) {
        self.mine = mine
        self.theirs = theirs
        self.theirsVersion = theirsVersion
        self.myChords = myChords
        standing = .open
    }

    private enum CodingKeys: String, CodingKey { case mine, theirs, theirsVersion, myChords, standing }

    /// A field added to `SongConflict` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mine = try c.decode(Song.self, forKey: .mine)
        theirs = try c.decode(Song.self, forKey: .theirs)
        theirsVersion = try c.decode(Int.self, forKey: .theirsVersion)
        myChords = try c.decode(.myChords, default: MyChords())
        standing = try c.decode(.standing, default: State.open)
    }

    /// open: the server's copy is shown and the person has not picked. songGone: a leader deleted the song meanwhile, or archived it while no date uses it.
    enum State: String, Codable { case open, songGone }
    enum Choice { case mine, theirs }
    enum Event {
        case songDeleted
        case chose(Choice)
    }
    /// What a move leaves: the question still up, or an answer the store carries out.
    enum Outcome: Equatable {
        case stillAsking(SongConflict)
        /// Send mine as a change on the version the person was shown; a newer server copy answers 409 and asks again.
        case sendMine(onVersion: Int)
        /// The song is gone from the server: save mine as a new song.
        case bringBack
        case keepTheirs
    }

    func after(_ event: Event) -> Outcome {
        switch (state, event) {
        case (.open, .songDeleted), (.songGone, .songDeleted):
            var gone = self
            gone.standing = .songGone
            return .stillAsking(gone)
        case (.open, .chose(.mine)): return .sendMine(onVersion: theirsVersion)
        case (.songGone, .chose(.mine)): return .bringBack
        case (_, .chose(.theirs)): return .keepTheirs
        }
    }
}

extension SyncState {
    /// My edit and the server's newer copy: the question opens, or starts over when one was already up for the song.
    mutating func record(_ conflict: SongConflict) {
        conflicts.removeAll { $0.id == conflict.id }
        conflicts.append(conflict)
    }

    /// A pull found the song deleted on the server while its question may be up.
    mutating func songDeleted(_ id: String) {
        guard let i = conflicts.firstIndex(where: { $0.id == id }), case .stillAsking(let next) = conflicts[i].after(.songDeleted) else { return }
        conflicts[i] = next
    }

    /// The person picked: the question leaves the list and what to do is answered. nil when no question is up for the song.
    mutating func choose(_ choice: SongConflict.Choice, for id: String) -> (SongConflict, SongConflict.Outcome)? {
        guard let i = conflicts.firstIndex(where: { $0.id == id }) else { return nil }
        let conflict = conflicts[i]
        let outcome = conflict.after(.chose(choice))
        conflicts.remove(at: i)
        return (conflict, outcome)
    }

    /// Makes one move of the outbox (`Outbox.after(_:)` is the only place a move is decided); written this way so a caller never reads and
    /// writes the same rows in one statement.
    mutating func move(_ event: Outbox.Event) {
        outbox = outbox.after(event)
        unanswered(.queueMoved(event, to: outbox))
    }

    /// The one move of the unanswered save.
    mutating func unanswered(_ event: UnansweredSave.Event) { unanswered = UnansweredSave.after(event, from: unanswered) }
}

/// Where this device stands with the server for one church. Optional on `SavedState`: nil until there is a church. A field a store saved earlier
/// lacks decodes to its default (`init(from:)`).
struct SyncState: Codable, Equatable {
    /// The church these rows belong to; a different church starts over.
    var churchID: UUID
    /// `serverTime` of the last pull, sent back as `since`.
    var since: Date?
    var lastSyncedAt: Date?
    /// Written only through `move(_:)`, which is `Outbox.after(_:)`: the compiler refuses any other write.
    private(set) var outbox = Outbox()
    /// The save this queue sent last, while it has no answer. Written only through `unanswered(_:)`.
    private(set) var unanswered: UnansweredSave?
    /// The version each church song had when this device last heard of it, sent back as `baseVersion`.
    var songVersions: [String: Int] = [:]
    /// The saves of each church song that went to the server and whose answer has not come, by song id. One of them may be the version the
    /// server holds (`SavedState.takeOwnSave`). Written only through `songSent` and `songHeard`.
    private(set) var unheardSongSaves: [String: [SongBody]] = [:]
    /// The words of each date on the server that were edited here and that the server has not taken yet, by date id. A date that has some has its
    /// `.sunday` change queued. Written only through `dateEdited` and `dateHeard`.
    private(set) var unsentDateWords: [String: Set<DateWord>] = [:]
    /// The fewest sets a date on the server was left with here since the server last took its sets, by date id, while a removed set is still to be
    /// told: the server moves its songs only when it hears of fewer sets, also when one was added again since.
    private(set) var fewestSets: [String: Int] = [:]
    /// The words of each church event on the server that were edited here and that the server has not taken yet, by event id. An event that has
    /// some has its `.event` change queued. Written only through `eventEdited` and `eventHeard`.
    private(set) var unsentEventWords: [String: Set<EventWord>] = [:]
    /// Everyone's ready marks: lineup song id, then person id.
    var readyMarks: [String: [String: Bool]] = [:]
    /// The dates this person told the leader they cannot make.
    var cantMake: Set<String> = []
    /// For a leader: who cannot make each published date, by Sunday id then person id, as the server last said.
    var unavailable: [String: [String]] = [:]
    /// For a leader: the group's members' away ranges that have not ended, by person id, as the server last said (PLS-327).
    var away: [String: [AwayRange]] = [:]
    /// Written only through `record`, `songDeleted` and `choose`, which go through `SongConflict.after(_:)`.
    private(set) var conflicts: [SongConflict] = []
    /// The server's starter library, once it has one; until then the five bundled hymns stand in.
    var starters: [Song] = []
    /// The licensed catalog the server offers this church (`SongLicence`), kept for offline use, plus the catalog songs a held date still
    /// plays after they left the catalog, archived so no list shows them. Empty while the catalog is not offered here.
    var catalog: [Song] = []
    /// Bundled starter hymns that became church songs when a lineup first used them.
    var adopted: Set<String> = []
    /// The last thing the server refused, in words, for the sync line in Settings.
    var lastRefusal: String?
    /// Local song ids the server has replaced, old to new.
    var renamedSongs: [String: String] = [:]
    /// Local date ids the server has replaced, old to new, so a page opened before a date's first save was answered finds it.
    var renamedServices: [String: String] = [:]
    /// Posts that took the server's id when their send was answered, by the id they had: a menu or an alert opened before holds the old one.
    var renamedPosts: [String: String]?
    /// The dates removed here or by the server, so a page that holds one of their ids says it was removed, where an id this phone has not
    /// pulled yet reads as still arriving.
    var removedServices: Set<String> = []
    /// Whether the dates here are the group's whole list as this person is given it now. Written only through `dateList(_:)`.
    private(set) var dateList = DateList.due
    /// Whether this phone has read the church's whole event list once, to hold the events added before it pulled them with `/changes`
    /// (a phone updated from a version without events asks only for what changed since).
    var eventsRead = false
    /// Whether this phone has read the whole group once with an app that keeps every removed song. An older app dropped a removed song no date
    /// here played, and the server sends a song again only when it changes, so until then a pull leaves `since` out.
    var removedSongsRead = false
    /// Whether this phone has read the whole group once with an app that keeps a date's key, tempo and time as the server has them. An older
    /// app kept one that was the song's own as nothing, which follows the song, and the server sends a date again only when the date changes.
    /// The same reading brings back who served on a started date and has left, whom an older app dropped.
    var plannedValuesRead = false
    /// How many half steps the name of a song's key here is from the name the server has, for each song where they differ: a corrected name
    /// waits to be sent. Every key held here that counts from it is the server's moved by as much (`SavedState+KeyNames`). Only for songs the
    /// server knows, whose ids never change.
    var keyNameShifts: [String: Int] = [:]
    /// The dates whose keys this phone sent and has not read since.
    var keysSentUnread: Set<String> = []
    /// Each new song's, date's or event's first save that started and is not answered, or was refused, by local id: the
    /// key it goes with (a song's local id comes from its title and a date's from its day, so neither can be the key itself) and, after a
    /// delete here, what is deleted. Written only through `firstSave(_:for:)`.
    private(set) var firstSaves: [String: FirstSave] = [:]
    /// The people without the app, as the server last said. Linked and removed ones stay, so the dates they served on can still name them.
    var people: [PersonDTO] = []
    /// For a leader: the open reports on the group's posts, as the server last said, less the ones decided here.
    var reports: [ReportDTO] = []
    /// The group's changes that wait, and what each is counted from (the parts list).
    var unsent = UnsentChanges()
    /// The church's events, as the server last said, with the ones added or changed here that are still waiting to be sent.
    var events: [GroupEvent] = []
    /// Local event ids the server has replaced, old to new, so a page opened before an event's first save was answered finds it.
    var renamedEvents: [String: String] = [:]
    /// The events deleted here or by the server, so an event page that holds one of their ids says it was removed, where an id this phone has
    /// not pulled yet reads as still arriving.
    var removedEvents: Set<String> = []

    // The five values `firstSaves` replaced, read from a store saved before and moved into it at launch (`migrateLegacyFirstSaves`). Nothing writes them.
    var legacySongClientIDs: [String: String]?
    var legacySundayClientIDs: [String: String]?
    var legacyEventsTried: Set<String>?
    var legacyEventsLeaving: [String: GroupEvent]?
    var legacySundaysLeaving: [String: GroupDate]?

    private enum CodingKeys: String, CodingKey {
        case churchID, since, lastSyncedAt, outbox, songVersions, unheardSongSaves, unsentDateWords, fewestSets, unsentEventWords, readyMarks, cantMake,
            unavailable, away, conflicts, starters, catalog, adopted, lastRefusal
        case unanswered
        case renamedSongs, renamedServices, renamedPosts, removedServices, dateList, eventsRead, removedSongsRead, firstSaves, people, reports, events,
            renamedEvents, removedEvents
        case plannedValuesRead, keyNameShifts, keysSentUnread, unsent
        case legacySongClientIDs = "songClientIDs"
        case legacySundayClientIDs = "sundayClientIDs"
        case legacyEventsTried = "eventsTried"
        case legacyEventsLeaving = "eventsLeaving"
        case legacySundaysLeaving = "sundaysLeaving"
    }
}

/// What an older version kept of a change of the parts list that waited.
private struct LegacySyncState: Decodable { var partsHeard: [String]? }

extension SyncState {
    /// A field added to `SyncState` must be read here too: a field left out still compiles, then is lost at the next launch and save.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        churchID = try c.decode(UUID.self, forKey: .churchID)
        since = try c.decodeIfPresent(Date.self, forKey: .since)
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
        outbox = try c.decode(Outbox.self, forKey: .outbox)
        unanswered = try c.decodeIfPresent(UnansweredSave.self, forKey: .unanswered)
        songVersions = try c.decode([String: Int].self, forKey: .songVersions)
        unheardSongSaves = try c.decode(.unheardSongSaves, default: [:])
        // A version before this field sent a date whole and did not keep which words were edited, so a change it left waiting still goes whole.
        unsentDateWords = try c.decode(.unsentDateWords, default: Self.wholeDates(in: outbox))
        fewestSets = try c.decode(.fewestSets, default: [:])
        unsentEventWords = try c.decode(.unsentEventWords, default: Self.wholeEvents(in: outbox))
        readyMarks = try c.decode([String: [String: Bool]].self, forKey: .readyMarks)
        cantMake = try c.decode(.cantMake, default: [])
        unavailable = try c.decode(.unavailable, default: [:])
        away = try c.decode(.away, default: [:])
        conflicts = try c.decode([SongConflict].self, forKey: .conflicts)
        starters = try c.decode([Song].self, forKey: .starters)
        catalog = try c.decode(.catalog, default: [])
        adopted = try c.decode(Set<String>.self, forKey: .adopted)
        lastRefusal = try c.decodeIfPresent(String.self, forKey: .lastRefusal)
        renamedSongs = try c.decode(.renamedSongs, default: [:])
        renamedServices = try c.decode(.renamedServices, default: [:])
        renamedPosts = try c.decodeIfPresent([String: String].self, forKey: .renamedPosts)
        removedServices = try c.decode(.removedServices, default: [])
        dateList = try c.decode(.dateList, default: .due)
        eventsRead = try c.decode(.eventsRead, default: false)
        removedSongsRead = try c.decode(.removedSongsRead, default: false)
        plannedValuesRead = try c.decode(.plannedValuesRead, default: false)
        keyNameShifts = try c.decode(.keyNameShifts, default: [:])
        keysSentUnread = try c.decode(.keysSentUnread, default: [])
        firstSaves = try c.decode(.firstSaves, default: [:])
        people = try c.decode(.people, default: [])
        reports = try c.decode(.reports, default: [])
        unsent = try c.decode(.unsent, default: UnsentChanges())
        // The parts list an older version kept as what its waiting change is counted from.
        if let heard = try LegacySyncState(from: decoder).partsHeard { unsent.handle(.partsCounted(from: heard)) }
        events = try c.decode(.events, default: [])
        renamedEvents = try c.decode(.renamedEvents, default: [:])
        removedEvents = try c.decode(.removedEvents, default: [])
        legacySongClientIDs = try c.decodeIfPresent([String: String].self, forKey: .legacySongClientIDs)
        legacySundayClientIDs = try c.decodeIfPresent([String: String].self, forKey: .legacySundayClientIDs)
        legacyEventsTried = try c.decodeIfPresent(Set<String>.self, forKey: .legacyEventsTried)
        legacyEventsLeaving = try c.decodeIfPresent([String: GroupEvent].self, forKey: .legacyEventsLeaving)
        legacySundaysLeaving = try c.decodeIfPresent([String: GroupDate].self, forKey: .legacySundaysLeaving)
    }

    /// Whether a pull may ask only for what changed since the last one: the whole group was read once with an app that keeps all of the answer.
    var readsOnlyChanges: Bool { removedSongsRead && plannedValuesRead }

    /// A change to a church song is about to go. Kept before it goes, so closing the app before the answer loses nothing.
    mutating func songSent(_ body: SongBody, for id: String) {
        if unheardSongSaves[id]?.contains(body) != true { unheardSongSaves[id, default: []].append(body) }
    }

    /// The server's copy of a church song came, as this version (nil: the server has the song no more), which settles every save sent before.
    mutating func songHeard(_ id: String, version: Int?) {
        songVersions[id] = version
        unheardSongSaves[id] = nil
        if version == nil { keyNameShifts[id] = nil }
    }

    /// These words of a date on the server were edited here.
    mutating func dateEdited(_ words: Set<DateWord>, for id: String) {
        guard !words.isEmpty else { return }
        unsentDateWords[id, default: []].formUnion(words)
        unanswered(.dateEdited(words, of: id))
    }

    /// A date on the server was left with this many sets here, fewer than it had. Its sets are among the edited words.
    mutating func setsRemoved(leaving count: Int, for id: String) { fewestSets[id] = min(count, fewestSets[id] ?? count) }

    /// These words of a date need no sending any more. `sets` is how many sets went, when they did. Sets that went before one was removed leave the
    /// removal to be told.
    mutating func dateHeard(_ words: Set<DateWord>, sets: Int?, for id: String) {
        if let sets, let fewest = fewestSets[id], fewest >= sets { fewestSets[id] = nil }
        guard let left = unsentDateWords[id]?.subtracting(fewestSets[id] == nil ? words : words.subtracting([.sets])) else { return }
        unsentDateWords[id] = left.isEmpty ? nil : left
    }

    private static func wholeDates(in outbox: Outbox) -> [String: Set<DateWord>] {
        outbox.reduce(into: [:]) { dates, op in
            if case .sunday(let id) = op, SavedState.isServerID(id) { dates[id] = Set(DateWord.allCases) }
        }
    }

    /// These words of an event on the server were edited here.
    mutating func eventEdited(_ words: Set<EventWord>, for id: String) {
        if !words.isEmpty { unsentEventWords[id, default: []].formUnion(words) }
    }

    /// These words of an event need no sending any more.
    mutating func eventHeard(_ words: Set<EventWord>, for id: String) {
        guard let left = unsentEventWords[id]?.subtracting(words) else { return }
        unsentEventWords[id] = left.isEmpty ? nil : left
    }

    /// As `wholeDates`: a version before `unsentEventWords` sent an event whole.
    private static func wholeEvents(in outbox: Outbox) -> [String: Set<EventWord>] {
        outbox.reduce(into: [:]) { events, op in
            if case .event(let id) = op, GroupEvent.isServerID(id) { events[id] = Set(EventWord.allCases) }
        }
    }

    /// The one move of the date list.
    mutating func dateList(_ event: DateList.Event) { dateList = dateList.after(event) }

    /// The one move of a first save. Answers the key a first save goes with after `.start`.
    @discardableResult
    mutating func firstSave(_ event: FirstSave.Event, for id: String) -> FirstSave? {
        var all = firstSaves
        let next = FirstSave.after(event, from: all[id])
        all[id] = next
        firstSaves = all
        return next
    }
}

extension SyncState {
    /// Gives each date deleted here after its first save started the same change as the schedule's, through the first save's one move.
    mutating func mapLeavingSundays(_ change: (GroupDate) -> GroupDate) {
        for (id, save) in firstSaves {
            if case .sunday(let service)? = save.leaving { firstSave(.deletedHere(.sunday(change(service))), for: id) }
        }
    }
}
