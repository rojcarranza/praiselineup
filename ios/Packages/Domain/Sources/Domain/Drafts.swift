import Foundation
import Observation

/// What unsaved work is about, and the group it goes to; nil for the person's own songs and for what is in no group.
public struct DraftKey: Hashable, Sendable {
    public enum Thing: Hashable, Sendable {
        /// A song in the text editor, and the same song in Edit chart: two drafts, since each is saved by its own page.
        case text(song: String)
        case chart(song: String)
        case note(song: String, section: Int, line: Int)
        /// What else a sheet of the song's page takes, such as its order or a link to listen to.
        case onSong(String, sheet: String)
        /// A chord or a word typed over Edit chart, by its place in the chart.
        case inChart(song: String, place: String)
        case newSong, combine, importReview
        /// A song of an import review, corrected before it is saved.
        case pictureSong(String)
        /// nil for one that is not made yet.
        case date(String?)
        case event(String?)
        /// Who plays what on a date, and how a song is played on it.
        case roles(date: String)
        case setlistSong(String, date: String)
        case post, songRequest
        /// A form with one of its kind in a group, such as the group's name.
        case form(String)
    }

    public let group: UUID?
    public let thing: Thing

    public init(_ thing: Thing, in group: UUID? = nil) {
        self.group = group
        self.thing = thing
    }

    /// The library's song the work is on.
    public var song: String? {
        switch thing {
        case .text(let song), .chart(let song), .note(let song, _, _), .onSong(let song, _), .inChart(let song, _): song
        default: nil
        }
    }

    /// The same key by the ids its song or date goes by now: the server gives one made on this phone another.
    fileprivate func renamed(_ names: Drafts.Names) -> DraftKey {
        let thing: Thing =
            switch thing {
            case .text(let song): .text(song: names.song(song))
            case .chart(let song): .chart(song: names.song(song))
            case .note(let song, let section, let line): .note(song: names.song(song), section: section, line: line)
            case .onSong(let song, let sheet): .onSong(names.song(song), sheet: sheet)
            case .inChart(let song, let place): .inChart(song: names.song(song), place: place)
            case .date(let id): .date(id.map(names.date))
            case .roles(let date): .roles(date: names.date(date))
            case .setlistSong(let song, let date): .setlistSong(names.song(song), date: names.date(date))
            default: thing
            }
        return DraftKey(thing, in: group)
    }
}

/// Unsaved work on one thing: the values its page shows in place of the saved ones. A page that closes leaves it here, and the page that
/// opens on the same thing next shows it.
@MainActor @Observable
public final class Draft {
    private var values: [String: Any] = [:]
    /// The names of the values that are unsaved work. A page may keep one here that is not, such as Edit chart with nothing changed yet.
    @ObservationIgnored private var work: Set<String> = []
    /// Whether any of it is unsaved. Changes only then, never as one types, so a view that asks is not drawn for each key.
    public private(set) var isHeld = false
    /// Whether it was saved or discarded, and nothing was kept in it since.
    public private(set) var isDone = false
    @ObservationIgnored fileprivate var changed: (Draft) -> Void = { _ in }

    /// One that no `Drafts` holds goes with its page.
    public init() {}

    public func value<Value>(_ name: String) -> Value? { values[name] as? Value }

    /// Keeps a value under its name, or with nil lets it go. `isWork` says whether it would be lost with the page.
    public func keep<Value>(_ value: Value?, as name: String, isWork: Bool = true) {
        values[name] = value
        if isDone { isDone = false }
        if value != nil, isWork { work.insert(name) } else { work.remove(name) }
        tell()
    }

    /// The person saved it or discarded it. The page may still be sliding off the screen, so it goes on showing the values; whichever page opens on
    /// the thing next starts without them.
    public func done() {
        work = []
        isDone = true
        isHeld = false
        changed(self)
    }

    private func tell() {
        guard isHeld == work.isEmpty else { return }
        isHeld = !work.isEmpty
        changed(self)
    }
}

/// The app's unsaved work, one draft for each song, date, event, post or note (`DraftKey`), held outside the pages: a page only shows its
/// draft, so closing it, for whatever reason, loses nothing. A draft goes when the person saves or discards it (`Draft.done`), and all of them go
/// with the person (`clear`). In memory only: a draft does not outlive the app's process.
@MainActor @Observable
public final class Drafts {
    /// The ids a song and a date go by now.
    public struct Names {
        let song: (String) -> String
        let date: (String) -> String

        public init(song: @escaping (String) -> String = { $0 }, date: @escaping (String) -> String = { $0 }) {
            self.song = song
            self.date = date
        }
    }

    /// The things with unsaved work now.
    public private(set) var held: Set<DraftKey> = []
    /// Counts the times all of them went, which also closes a form that is up.
    public private(set) var clears = 0
    @ObservationIgnored private var drafts: [DraftKey: Draft] = [:]
    @ObservationIgnored public var names = Names()

    public init() {}

    /// The draft a page on this thing shows. The page keeps the one it opened with, since a draft that is done makes way for a new one.
    public func draft(_ key: DraftKey) -> Draft {
        if let draft = existing(key) { return draft }
        let draft = Draft()
        draft.changed = { [weak self] in self?.follow($0, on: key) }
        drafts[key] = draft
        return draft
    }

    /// The draft on this thing if it holds unsaved work.
    public func heldDraft(_ key: DraftKey) -> Draft? { existing(key).flatMap { $0.isHeld ? $0 : nil } }

    /// Whether any page or sheet of this song has unsaved work.
    public func holdsWork(on song: String) -> Bool {
        guard !held.isEmpty else { return false }
        let now = names.song(song)
        return held.contains { $0.song.map(names.song) == now }
    }

    /// The person left: nothing they typed stays for the next one.
    public func clear() {
        for draft in Array(drafts.values) { draft.done() }
        drafts = [:]
        clears += 1
    }

    /// The person dropped what they imported, with what they corrected in it.
    public func endImport() {
        end { if case .pictureSong = $0 { true } else { $0 == .importReview } }
    }

    /// Edit chart closed on this song, saved or discarded: a chord or word half typed over it was for that chart.
    public func endEditChart(of song: String) {
        let now = names.song(song)
        end { if case .inChart(let id, _) = $0 { names.song(id) == now } else { false } }
    }

    private func end(_ isEnded: (DraftKey.Thing) -> Bool) {
        for (key, draft) in Array(drafts) where isEnded(key.thing) { draft.done() }
    }

    private func existing(_ key: DraftKey) -> Draft? {
        if let draft = drafts[key] { return draft }
        let now = key.renamed(names)
        return drafts.first { $0.key.renamed(names) == now }?.value
    }

    private func follow(_ draft: Draft, on key: DraftKey) {
        if draft.isHeld {
            // A page that stayed open after its draft was done, and is typed in again.
            drafts[key] = draft
            held.insert(key)
        } else if drafts[key] == nil || drafts[key] === draft {
            held.remove(key)
            if draft.isDone { drafts[key] = nil }
        }
    }
}
