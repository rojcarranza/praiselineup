import Domain
import Foundation

/// What Edit chart's draft holds: the session, and the group it was opened in.
struct ChartSitting {
    static let name = "chart"

    var session: ChartEditSession
    var group: UUID?

    static func unsaved(_ session: ChartEditSession) -> String {
        session.songChanged
            ? String(localized: "You changed everyone's chart and have not saved.") : String(localized: "You changed the chart and have not saved.")
    }

    /// What to ask about once the server ended the sign-in and the page is gone: no page is left to ask about a deleted song after Save, so the
    /// question does.
    @MainActor func left(in store: Store, done: @escaping () -> Void) -> SaveQuestion.Work? {
        guard session.hasChanges else { return nil }
        guard store.takes(session.saved.song, openedIn: group) else { return .thatNothingSaves(words: session.song.chordPro, done: done) }
        if store.savesAsNew(session, openedIn: group) {
            return .onDeletedSong(done: done) {
                var session = session
                return store.saveAsNew(&session, openedIn: group)
            }
        }
        return SaveQuestion.Work(message: Self.unsaved(session), done: done) {
            var session = session
            switch store.saveChart(&session, openedIn: group) {
            case .saved, .savedMarks, .asked: return true
            case .removed, .nothing: return false
            }
        }
    }
}
