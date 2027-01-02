import SwiftUI

/// In Edit chart, says that the song was changed by a teammate, or deleted, while this was open, so Save will ask.
struct ChartBehindBanner: View {
    let edit: ChartEditSession
    let store: Store
    /// Whether Save can make a new song of one that is gone (`SongPageModel.canSaveAsNew`).
    let canSaveAsNew: Bool

    var body: some View {
        let id = store.currentSongID(edit.song.id)
        let stored = store.song(id)
        if edit.isGone(stored: stored) {
            PLBanner(tone: .info, icon: "info", message: RemovedSongWords.message(canSave: canSaveAsNew))
                .accessibilityIdentifier("edit-behind")
        } else if edit.mayChangeTeam, edit.isBehind(stored: stored, version: store.songVersion(id)) {
            let removed = stored == nil || (stored?.archived == true && !store.isUsed(id))
            PLBanner(
                tone: .info, icon: "info",
                message: removed
                    ? String(localized: "This song was removed while you were editing. Saving for everyone asks whether to bring it back.")
                    : store.words(ofSong: id).isBand
                        ? String(localized: "The band's song changed while you were editing. Saving for everyone asks which one to keep.")
                        : String(localized: "The team's song changed while you were editing. Saving for everyone asks which one to keep.")
            )
            .accessibilityIdentifier("edit-behind")
        }
    }
}
