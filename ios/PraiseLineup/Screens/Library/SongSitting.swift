import Domain
import Foundation

/// What the song editor's draft holds: the words typed, the sitting they belong to and what Save needs to know of the song they are for.
struct SongSitting {
    static let name = "sitting"

    var draft = SongEditorDraft()
    /// Its mode is fixed when the editor opens, and it says whether typed changes are unsaved.
    var session = SongEditorSession(mode: .new, opening: SongEditorDraft())
    /// The song and its server version when the editor opened, so Save can tell that a teammate's newer one arrived since. Nil for a new song.
    var opened: SongEditorOpening?
    /// Where a new song goes, taken when the editor opened so a plus tap beside it cannot change it.
    var startedFor: AddTarget = .mine
    /// A tag typed but not added yet; Save adds it.
    var typedTag = ""

    var isWork: Bool {
        guard session.phase != .saved else { return false }
        return session.hasUnsavedWork || !typedTag.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// What to ask about once the server ended the sign-in. Nil for a new song and for one that is not whole yet, which no Save can take: those
    /// wait in the app for the same person.
    @MainActor func left(in store: Store, done: @escaping () -> Void) -> SaveQuestion.Work? {
        guard isWork, let opened else { return nil }
        var whole = draft
        whole.addTag(typedTag)
        guard store.takes(opened.song, openedIn: opened.group) else { return .thatNothingSaves(words: whole.text, done: done) }
        guard whole.isComplete else { return nil }
        let save = { [whole] in store.saveHeld(whole, openedOn: opened) }
        if store.savesAsNew(opened) { return .onDeletedSong(done: done, save: save) }
        return SaveQuestion.Work(
            message: opened.song.own == true
                ? String(localized: "You changed the chart and have not saved.") : String(localized: "You changed everyone's chart and have not saved."),
            done: done, save: save)
    }
}
