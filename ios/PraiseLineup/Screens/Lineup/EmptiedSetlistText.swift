import Domain
import Foundation

extension Store {
    /// What a leader reads about a setlist with no songs that the team has, or that is on its way to them, a whole sentence for each kind of
    /// group; nil for one the team never had.
    func emptiedSetlistText(_ phase: SetlistPhase) -> String? {
        switch phase {
        case .none, .draft: nil
        case .editWaiting:
            words.isBand
                ? String(localized: "Edited. Your band still sees the earlier setlist, and no songs once you publish. Publishing sends no new notice.")
                : String(localized: "Edited. Your team still sees the earlier setlist, and no songs once you publish. Publishing sends no new notice.")
        case .publishing, .publishingEdit:
            words.isBand
                ? String(localized: "Publishing. Your band sees no songs once your band has this change.")
                : String(localized: "Publishing. Your team sees no songs once your church has this change.")
        case .published:
            words.isBand
                ? String(localized: "Published to your band. Your band sees no songs on Next gig.")
                : String(localized: "Published to your church. Your team sees no songs on This Sunday.")
        }
    }

    /// The same on a page that shows the date, until the team has the empty setlist: then the page says there is none yet, as for a new date.
    func emptiedSetlistText(on date: GroupDate) -> String? {
        guard isLeader, date.lineup != .published, lineup(for: date.id).entries.isEmpty else { return nil }
        return emptiedSetlistText(date.lineup)
    }
}
