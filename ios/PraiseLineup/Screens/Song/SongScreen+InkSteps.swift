import SwiftUI

/// The top bar's Undo, Redo and Clear for a drawing, and where the drawing's steps belong.
extension SongScreen {
    func inkStepButton(_ icon: String, label: LocalizedStringKey, id: String, enabled: Bool, action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) {
                PLIcon(name: icon, size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                    .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
            }
            .disabled(!enabled).opacity(enabled ? 1 : 0.4)
            .accessibilityLabel(label).accessibilityIdentifier(id)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    /// What Clear says it removes, and for a drawing shared with the team that it leaves their charts too.
    func clearMessage(_ song: Song, _ prefs: SongPrefs) -> String {
        let base = String(localized: "This removes everything you drew on \(song.title) in this key and view. Undo brings it back until you leave the song.")
        let shared = store.ink(song.id, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs))?.shared == true
        guard shared else { return base }
        return base + " " + String(localized: "It also leaves your \(store.words.group)'s charts.")
    }

    /// The song, key, capo and view the drawing is on: the steps end when any of them changes.
    func inkPlace(_ song: Song, _ prefs: SongPrefs) -> String { "\(song.id)|\(prefs.key ?? song.key)|\(prefs.capo)|\(lyricsOnly(prefs))" }
}
