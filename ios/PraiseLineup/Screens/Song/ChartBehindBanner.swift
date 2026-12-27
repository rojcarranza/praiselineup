import SwiftUI

/// In Edit chart, says that a pull brought a teammate's change to the song, or its removal, while this was open, so Save for everyone will ask.
struct ChartBehindBanner: View {
    let edit: ChartEditSession
    let store: Store

    var body: some View {
        let id = store.currentSongID(edit.song.id)
        let stored = store.song(id)
        if edit.mayChangeTeam, edit.isBehind(stored: stored, version: store.songVersion(id)) {
            let removed = stored == nil || (stored?.archived == true && !store.isUsed(id))
            PLBanner(
                tone: .info, icon: "info",
                message: removed
                    ? String(localized: "This song was removed while you were editing. Saving for everyone asks whether to bring it back.")
                    : String(localized: "The team's song changed while you were editing. Saving for everyone asks which one to keep.")
            )
            .accessibilityIdentifier("edit-behind")
        }
    }
}
