import Domain
import Foundation

/// The first save of one new song, date or event, by its local id (PLS-610, folded into PLS-418). A first save may reach the server
/// without the answer reaching the phone, so the phone remembers that it started: a send repeated after a timeout or a kill says it is the same
/// save, and a delete made meanwhile follows the save to the server's id instead of being lost.
///
/// One value holds the state and `after(_:from:)` makes every move (docs/state-machines/build-plan.md, rules 1 and 2): `SyncState` keeps
/// the values in a table only `SyncState.firstSave(_:for:)` writes.
///
/// States: waiting (no value yet: nothing was sent), `started`, `editedHere` (an event's or a date's words changed here after it started, so the
/// server may hold older ones), `deletedHere` (deleted here after it started; the thing is kept so the delete can follow it), `refused` (the last
/// try was refused: it stays on this phone, marked Not sent, until it is sent again or deleted, and a delete then only drops it here; the key is
/// kept, since the server may hold the thing from an earlier send). An answer leaves no value, and neither does a refusal of something already
/// deleted here, or the thing leaving this phone for good.
struct FirstSave: Codable, Equatable {
    enum Kind: String, Codable { case song, sunday, event }

    /// What was deleted here after its first save started.
    enum Leaving: Codable, Equatable {
        case sunday(GroupDate)
        case event(GroupEvent)
    }

    enum Phase: Equatable { case started, editedHere, deletedHere, refused }

    enum Event {
        /// The first save is about to go (or went again). A value that exists keeps its key, a refused one too: an earlier send whose answer was
        /// lost may have been taken before the refusal. A song's says the words this send carries.
        case start(Kind, key: String, song: SongBody? = nil)
        /// These words of an event were edited here while its first save is not answered. A song sends neither this nor the next: the words each
        /// send carried tell whether it was edited (`isUnedited`).
        case eventEditedHere(Set<EventWord>)
        /// These words of a date were edited here while its first save is not answered.
        case dateEditedHere(Set<DateWord>)
        /// The thing was deleted here while its first save is not answered: it is kept for the delete to follow it.
        case deletedHere(Leaving)
        /// The server answered the first save.
        case answered
        /// The save was refused, in these words, by the server or by the phone before it sent anything. The server may still hold the thing from
        /// an earlier send whose answer was lost.
        case refused(String)
        /// The thing is gone from this phone and no delete follows it. A new song of the same title gets the same local id and is a save of its own.
        case dropped
    }

    let kind: Kind
    /// What the server is told to know the save by: a song's or a date's own key, an event's local id.
    let key: String
    /// Set exactly while the phase is `deletedHere`.
    private(set) var leaving: Leaving?
    /// Optional because a value saved by 0.7.0 or earlier has no such field, and must still read.
    private(set) var edited: Bool?
    /// Which of a date's words were edited here. The others are the server's to say once it answers.
    private(set) var dateWords: Set<DateWord>?
    /// The same of an event's words. nil on one edited with a version of the app that did not keep which: then any of them may have been.
    private(set) var eventWords: Set<EventWord>?
    /// The different words a song's sends carried, oldest first; the server may hold any of them. nil on a value saved before these were
    /// kept: whether that song was edited here is then unknown, and stays so.
    private(set) var sentSongs: [SongBody]?
    /// The server's words when it refused the save, until it is sent again. Optional, and so nil on a value saved before refusals were kept.
    private(set) var refusal: String?

    /// Whether every send of a new song carried these words, so nobody edited it here since the first one left. Words put back as they were
    /// after others went out are an edit: the server may hold the others.
    func isUnedited(_ song: SongBody) -> Bool { sentSongs == [song] }

    var phase: Phase { leaving != nil ? .deletedHere : refusal != nil ? .refused : edited == true ? .editedHere : .started }

    /// The value after `event`, or nil when the first save is over (or never started).
    static func after(_ event: Event, from current: FirstSave?) -> FirstSave? {
        switch event {
        case .start(let kind, let key, let song):
            guard var current else { return FirstSave(kind: kind, key: key, sentSongs: song.map { [$0] }) }
            current.refusal = nil
            if let song, current.sentSongs?.contains(song) == false { current.sentSongs?.append(song) }
            return current
        case .eventEditedHere(let words):
            guard var current, !words.isEmpty else { return current }
            // One edited before the words were kept stays one that may have any of them edited.
            if current.edited != true || current.eventWords != nil { current.eventWords = (current.eventWords ?? []).union(words) }
            current.edited = true
            return current
        case .dateEditedHere(let words):
            guard var current, !words.isEmpty else { return current }
            current.edited = true
            current.dateWords = (current.dateWords ?? []).union(words)
            return current
        case .deletedHere(let leaving):
            guard var current else { return nil }
            current.refusal = nil
            current.leaving = leaving
            return current
        case .refused(let words):
            // The key stays for the next send: with a new one the server would make the thing a second time.
            guard var current, current.leaving == nil else { return nil }
            current.refusal = words
            return current
        case .answered, .dropped:
            return nil
        }
    }
}

extension SyncState {
    /// Whether the first save of this local id started and is neither answered nor refused: a delete then has to follow it. After a refusal the
    /// next pull lists what the server holds as a thing of its own, so a delete here is of this phone's copy alone.
    func firstSaveStarted(_ id: String) -> Bool { firstSaves[id].map { $0.phase != .refused } ?? false }

    /// The new dates the server refused, each with its words, less those with a change waiting, which sends the date again.
    var refusedDates: [String: String] { refusals(of: .sunday) { outbox.holdsDate($0) } }

    /// The new group songs the server refused, each with its words, less those waiting to be sent again.
    var refusedSongs: [String: String] { refusals(of: .song) { outbox.contains(.song($0)) } }

    private func refusals(of kind: FirstSave.Kind, unless waits: (String) -> Bool) -> [String: String] {
        firstSaves.compactMapValues { $0.kind == kind ? $0.refusal : nil }.filter { !waits($0.key) }
    }

    /// The rows of the server's list this phone takes for a group that is not open. While the first save of one of `unsent` is not answered,
    /// the server may already list that thing, under an id only the answer tells: taken now, it would stand beside the one made here. Nothing
    /// in the list says which row it is, so every row whose id is not `known` here waits for the read after the answer, as in the open group,
    /// which reads nothing until its own changes are sent.
    func takeable<Row>(_ rows: [Row], id: (Row) -> UUID, known: Set<String>, unsent: Set<String>) -> [Row] {
        guard unsent.contains(where: firstSaveStarted) else { return rows }
        return rows.filter { known.contains(id($0).uuidString) }
    }

    /// An event or a date deleted here after its first save started.
    func leavingEvent(_ id: String) -> GroupEvent? {
        if case .event(let event)? = firstSaves[id]?.leaving { event } else { nil }
    }
    func leavingSunday(_ id: String) -> GroupDate? {
        if case .sunday(let service)? = firstSaves[id]?.leaving { service } else { nil }
    }

    /// A store saved before the first-save value held these five values apart. Each becomes a value; the old fields are then nil.
    mutating func migrateLegacyFirstSaves() {
        for (id, key) in legacySongClientIDs ?? [:] { firstSave(.start(.song, key: key), for: id) }
        for (id, key) in legacySundayClientIDs ?? [:] { firstSave(.start(.sunday, key: key), for: id) }
        for id in legacyEventsTried ?? [] { firstSave(.start(.event, key: id), for: id) }
        for (id, event) in legacyEventsLeaving ?? [:] {
            firstSave(.start(.event, key: id), for: id)
            firstSave(.deletedHere(.event(event)), for: id)
        }
        for (id, service) in legacySundaysLeaving ?? [:] {
            firstSave(.start(.sunday, key: legacySundayClientIDs?[id] ?? UUID().uuidString), for: id)
            firstSave(.deletedHere(.sunday(service)), for: id)
        }
        legacySongClientIDs = nil
        legacySundayClientIDs = nil
        legacyEventsTried = nil
        legacyEventsLeaving = nil
        legacySundaysLeaving = nil
    }

    /// An app from before refusals were kept forgot the first save of a date the server refused. Such a date has no id of the server's, no first
    /// save and nothing waiting, and only this phone holds it. It reads as refused, in no words, so it is marked and its person can delete it.
    mutating func markDatesRefusedEarlier(_ dates: [GroupDate]) {
        for date in dates where !SavedState.isServerID(date.id) && firstSaves[date.id] == nil && !outbox.holdsDate(date.id) {
            firstSave(.start(.sunday, key: UUID().uuidString), for: date.id)
            firstSave(.refused(""), for: date.id)
        }
    }
}

extension SavedState {
    /// Brings every sync row on the phone, the open group's and each parked group's, to the first-save value.
    mutating func migrateLegacyFirstSaves() {
        sync?.migrateLegacyFirstSaves()
        let dates = services ?? []
        sync?.markDatesRefusedEarlier(dates)
        for id in (parked).keys {
            parked[id]?.rows.sync?.migrateLegacyFirstSaves()
            let dates = parked[id]?.rows.services ?? []
            parked[id]?.rows.sync?.markDatesRefusedEarlier(dates)
        }
    }
}
