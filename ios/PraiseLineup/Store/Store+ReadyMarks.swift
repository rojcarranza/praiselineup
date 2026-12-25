import Domain
import Foundation

extension SavedState {
    /// This person's marks, stored as `readyByDate`.
    var readyMarks: ReadyMarks { readyByDate }

    /// The one place the state's marks change.
    mutating func readyEvent(_ event: ReadyMarks.Event) {
        let next = readyMarks.after(event)
        readyByDate = next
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
        for (id, var group) in parked {
            guard let old = group.ready else { continue }
            group.ready = nil
            if let next = (group.services ?? []).filter({ $0.date >= today }).min(by: { $0.date < $1.date }) {
                let songs = old.intersection(group.lineups?[next.id]?.songIDs ?? [])
                group.readyMarks = group.readyMarks.after(.migrated(date: next.id, songs: songs))
            }
            parked[id] = group
        }
    }
}
