import Domain
import Foundation

/// What the song editor holds unsaved, kept where `SaveQuestion` still finds it once the server ended the sign-in and the editor is gone.
@MainActor final class HeldDraft {
    /// The song the editor opened on; nil for a new song, which is in no group's library yet.
    var opened: SongEditorOpening?
    /// Nil with nothing typed.
    var draft: SongEditorDraft?
    /// A tag typed but not added yet, which Save adds.
    var tag = ""

    /// What to ask about once the sign-in ended.
    func left(in store: Store) -> SaveQuestion.Work? {
        guard let opened, var draft, draft.isComplete else { return nil }
        draft.addTag(tag)
        let save = { [draft] in store.saveHeld(draft, openedOn: opened) }
        if store.savesAsNew(opened) { return .onDeletedSong(save: save) }
        return SaveQuestion.Work(
            message: opened.song.own == true
                ? String(localized: "You changed the chart and have not saved.") : String(localized: "You changed everyone's chart and have not saved."),
            save: save)
    }
}
