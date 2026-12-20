import Foundation

/// This person's ready marks, kept for each date's song (PLS-492 change 22). A mark belongs to the date it was made for: the song on
/// this Sunday and the same song on the next date are two marks, as the server keeps them (one per lineup song).
///
/// `byDate` is the one value; it is `private(set)`, so only `after(_:)` in this file can move it. Whether a mark has reached the server
/// is the outbox's to say (`.ready(date, song)`), not a second state here.
struct ReadyMarks: Codable, Equatable {
    private(set) var byDate: [String: Set<String>] = [:]

    enum Event: Equatable {
        /// The person ticked or unticked Mark ready for a song on a date.
        case marked(date: String, song: String)
        case unmarked(date: String, song: String)
        /// The server's answer for the person's own mark (a mark still queued is not pulled over).
        case pulled(date: String, song: String, ready: Bool)
        /// Only these dates still stand (the schedule's dates from today on); the marks of every other date end with them.
        case datesKept(Set<String>)
        case dateRenamed(from: String, to: String)
        case dateRemoved(String)
        case songRenamed(from: String, to: String)
        case songForgotten(String)
        /// The set from before marks were kept per date: it was this Sunday's.
        case migrated(date: String, songs: Set<String>)
        /// Another group's rows start from nothing.
        case cleared
    }

    var isEmpty: Bool { byDate.isEmpty }

    func isReady(_ song: String, on date: String) -> Bool { byDate[date]?.contains(song) == true }

    func hasAny(on date: String) -> Bool { byDate[date]?.isEmpty == false }

    /// How many of these songs are marked ready for this date.
    func count(of songs: [String], on date: String) -> Int { songs.filter { isReady($0, on: date) }.count }

    /// The next value: every move of a mark goes through here.
    func after(_ event: Event) -> ReadyMarks {
        var next = self
        switch event {
        case .marked(let date, let song): next.byDate[date, default: []].insert(song)
        case .unmarked(let date, let song): next.remove(song, on: date)
        case .pulled(let date, let song, let ready):
            if ready { next.byDate[date, default: []].insert(song) } else { next.remove(song, on: date) }
        case .datesKept(let dates): next.byDate = byDate.filter { dates.contains($0.key) }
        case .dateRenamed(let old, let new):
            if let songs = next.byDate.removeValue(forKey: old) { next.byDate[new, default: []].formUnion(songs) }
        case .dateRemoved(let date): next.byDate[date] = nil
        case .songRenamed(let old, let new):
            for (date, songs) in byDate where songs.contains(old) {
                next.byDate[date]?.remove(old)
                next.byDate[date]?.insert(new)
            }
        case .songForgotten(let song):
            for date in byDate.keys { next.remove(song, on: date) }
        case .migrated(let date, let songs):
            if !songs.isEmpty { next.byDate[date, default: []].formUnion(songs) }
        case .cleared: next.byDate = [:]
        }
        return next
    }

    private mutating func remove(_ song: String, on date: String) {
        byDate[date]?.remove(song)
        if byDate[date]?.isEmpty == true { byDate[date] = nil }
    }
}

extension ChurchState {
    /// This person's marks. Stored as `readyByDate`, nil until a mark is made, so a store saved earlier still reads.
    var readyMarks: ReadyMarks { readyByDate ?? ReadyMarks() }

    /// The one place the state's marks change.
    mutating func readyEvent(_ event: ReadyMarks.Event) {
        let next = readyMarks.after(event)
        readyByDate = next.isEmpty ? nil : next
    }

    /// A store saved before marks were kept per date holds one set of song ids. It was this Sunday's: those of its songs still in this
    /// Sunday's setlist become this date's marks, and the rest were old marks and go.
    mutating func migrateLegacyReady() {
        if let old = ready {
            ready = nil
            if let sunday = serviceList().first?.id {
                readyEvent(.migrated(date: sunday, songs: old.intersection(lineup(for: sunday).songIDs)))
            }
        }
        // A parked group's set was its next date's, the same way.
        let today = Calendar.current.startOfDay(for: PLClock.now)
        for (id, var group) in parked ?? [:] {
            guard let old = group.ready else { continue }
            group.ready = nil
            if let next = (group.services ?? []).filter({ $0.date >= today }).min(by: { $0.date < $1.date }) {
                let songs = old.intersection(group.lineups?[next.id]?.songIDs ?? [])
                group.readyMarks = (group.readyMarks ?? ReadyMarks()).after(.migrated(date: next.id, songs: songs))
            }
            parked?[id] = group
        }
    }
}
