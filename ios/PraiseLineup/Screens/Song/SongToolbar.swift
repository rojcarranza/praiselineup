import Domain
import SwiftUI

/// The song page's top bar: the full-screen button, giving the song to a group, sharing it as text, the more menu, Draw with its Undo, Redo
/// and Clear, Listen and Edit chart (or Done while editing). Owns the two questions it asks: delete or archive, and clear the drawing.
/// iOS moves what the bar has no room for into a menu of its own, which lists a button by its label's words and does not open when no button
/// has any (issue #1688). So every button's label is its name and icon (`named`) and its style draws the circle; Draw, Listen and Edit chart
/// stay in the bar longest, and More moves first, so the bar never shows two menus with three dots.
struct SongToolbar: ViewModifier {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    var focus: Binding<Bool>?
    @Binding var sheet: SongSheet?

    @Environment(\.dismiss) private var dismiss
    /// The song to delete or archive, while its dialog is up.
    @State private var removing: Song?
    /// The Clear drawing alert is up (PLS-461).
    @State private var clearingInk = false

    private var model: SongPageModel { click.model }
    private var edit: ChartEditSession? { model.edit }
    private var drawing: Bool { model.drawing }

    func body(content: Content) -> some View {
        content
            .toolbar { bar }
            // An alert, so Cancel and the destructive choice sit where the others do; Undo brings the drawing back until the person leaves the song.
            .alert("Clear your drawing?", isPresented: $clearingInk) {
                Button("Cancel", role: .cancel) {}
                Button("Clear drawing", role: .destructive) {
                    click.store.clearInk(
                        for: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: click.context.lyricsOnly(prefs))
                }
            } message: {
                Text(clearMessage)
            }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if let focus, edit == nil {
            ToolbarItem(placement: .topBarLeading) {
                PLIconButton(
                    icon: focus.wrappedValue ? "minimize-2" : "maximize-2", variant: .secondary, size: 34,
                    label: focus.wrappedValue ? "Show setlist" : "Full screen chart"
                ) { withAnimation(PLMotion.easeOut) { focus.wrappedValue.toggle() } }
            }
            .sharedBackgroundVisibility(.hidden)  // the design's plain circle, not a circle inside the bar's glass
        }
        // A song of my own can be given to a group I lead: the group gets its own copy (PRD L).
        if song.own == true, !click.store.groupsToAddTo.isEmpty, edit == nil, !drawing {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(click.store.groupsToAddTo) { group in
                        Button(group.church.name) { click.store.copyToGroup(song.id, group: group.id) }
                    }
                } label: {
                    named("Add to a group", icon: "users")
                }
                .menuStyle(.button).buttonStyle(SongBarCircle())
                .accessibilityLabel("Add to a group").accessibilityIdentifier("song-add-to-group")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        // A song shared under an open licence (CC BY 3.0 or 4.0) can always be taken out as text; the licence forbids locking it away.
        if edit == nil, !drawing, song.isOpenLicence {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: song.sharedText, subject: Text(song.title)) {
                    Label {
                        Text("Share chart as text")
                    } icon: {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .medium)).foregroundStyle(PLColor.textPrimary)
                    }
                }
                .buttonStyle(SongBarCircle())
                .accessibilityLabel("Share chart as text").accessibilityIdentifier("song-share-text")
            }
            .sharedBackgroundVisibility(.hidden)
        }
        if edit == nil, !drawing, click.store.canRemove(song.id) {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(click.store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                } label: {
                    named("More", icon: "ellipsis")
                }
                .menuStyle(.button).buttonStyle(SongBarCircle())
                .accessibilityLabel("More").accessibilityIdentifier("song-more")
                .removeSongDialog($removing, store: click.store) { dismiss() }
            }
            .sharedBackgroundVisibility(.hidden).visibilityPriority(.low)
        }
        if drawing, edit == nil {
            // Undo, Redo and Clear take back what was drawn; the other buttons wait until Done (PLS-461).
            let key = song.chartKey(prefs)
            let only = click.context.lyricsOnly(prefs)
            inkStepButton(
                "undo-2", label: "Undo drawing", id: "song-ink-undo", enabled: click.store.canUndoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
            ) {
                click.store.undoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
            }
            inkStepButton(
                "redo-2", label: "Redo drawing", id: "song-ink-redo", enabled: click.store.canRedoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
            ) {
                click.store.redoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
            }
            inkStepButton(
                "trash", label: "Clear drawing", id: "song-ink-clear", enabled: click.store.hasInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
            ) {
                clearingInk = true
            }
        }
        if edit == nil {
            // Draw: ink on the chart, kept on this device. Apple Pencil draws at once; this button lets a finger draw too.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    model.drawing.toggle()
                } label: {
                    named(drawing ? "Done drawing" : "Draw", icon: drawing ? "check" : "pen-tool", color: drawing ? PLColor.textOnAccent : PLColor.textPrimary)
                }
                .buttonStyle(SongBarCircle(fill: drawing ? PLColor.accentFill : PLColor.surfaceSunken))
                .accessibilityLabel(drawing ? "Done drawing" : "Draw").accessibilityIdentifier("song-draw")
            }
            .sharedBackgroundVisibility(.hidden).visibilityPriority(.high)
            if !drawing {
                // Listen: the song in Spotify, for everyone (PLS-64).
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sheet = .listen(.recording, changing: false)
                    } label: {
                        named("Listen", icon: "headphones")
                    }
                    .buttonStyle(SongBarCircle())
                    .accessibilityLabel("Listen").accessibilityIdentifier("song-listen")
                }
                .sharedBackgroundVisibility(.hidden).visibilityPriority(.high)
                // Edit chart (PLS-112): everyone marks chords on their own chart by tapping; a leader also changes the team's chart here, or
                // in the text editor one tap further.
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        click.startEditing(song)
                    } label: {
                        named("Edit chart", icon: "pencil")
                    }
                    .buttonStyle(SongBarCircle())
                    .accessibilityLabel("Edit chart").accessibilityIdentifier("song-edit")
                }
                .sharedBackgroundVisibility(.hidden).visibilityPriority(.high)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                PLButton(title: "Done", size: .sm) { model.leave(.done) }.fixedSize().accessibilityIdentifier("edit-done")
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private func named(_ name: LocalizedStringKey, icon: String, color: Color = PLColor.textPrimary) -> some View {
        Label {
            Text(name)
        } icon: {
            PLIcon(name: icon, size: 17, color: color)
        }
    }

    private func inkStepButton(_ icon: String, label: LocalizedStringKey, id: String, enabled: Bool, action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) {
                named(label, icon: icon)
            }
            .buttonStyle(SongBarCircle())
            .disabled(!enabled).opacity(enabled ? 1 : 0.4)
            .accessibilityLabel(label).accessibilityIdentifier(id)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    /// What Clear says it removes, and for a drawing shared with the team that it leaves their charts too.
    private var clearMessage: String {
        let store = click.store
        let base = String(localized: "This removes everything you drew on \(song.title) in this key and view. Undo brings it back until you leave the song.")
        let shared = store.ink(song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: click.context.lyricsOnly(prefs))?.shared == true
        guard shared else { return base }
        return base + " " + String(localized: "It also leaves your \(store.words(ofSong: song.id).group)'s charts.")
    }
}

/// The design's plain circle round a bar button's icon.
private struct SongBarCircle: ButtonStyle {
    var fill = PLColor.surfaceSunken

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).frame(width: 34, height: 34).background(fill, in: Circle())
            .frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
