import SwiftUI

/// In Edit chart, says that a pull brought the team's newer chart while this was open, so Save for everyone will ask which to keep.
struct ChartBehindBanner: View {
    let edit: ChartEditSession
    let store: ChurchStore

    var body: some View {
        let id = store.currentSongID(edit.song.id)
        if edit.mayChangeTeam, edit.isBehind(stored: store.song(id), version: store.state.sync?.songVersions[id]) {
            PLBanner(
                tone: .info, icon: "info",
                message: String(localized: "The team's chart changed while you were editing. Saving for everyone asks which one to keep.")
            )
            .accessibilityIdentifier("edit-behind")
        }
    }
}
