import Domain
import SwiftUI

/// What both editors say of a song that left the library while they had it open.
enum RemovedSongWords {
    static func message(canSave: Bool) -> String {
        canSave
            ? String(localized: "The song you opened is no longer in the library. Saving makes a new song.")
            : String(localized: "The song you opened is no longer in the library, and you cannot add songs to its group. A group's songs stay in that group.")
    }
}

/// What Edit chart asks of the page around the chart: its title and its way out (Done, which has the app's root ask about unsaved changes,
/// `SaveQuestion`), the question whether a deleted song's change becomes a new song, and the text editor Edit as text opens. Owns whether
/// that editor is shown.
struct SongEditHost: ViewModifier {
    let song: Song
    let click: SongClick

    @Environment(LeaveGate.self) private var gate
    @Environment(RecordingSession.self) private var recording
    @State private var textEditorShown = false

    private var model: SongPageModel { click.model }
    private var edit: ChartEditSession? { model.edit }

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(edit == nil ? "" : "Edit chart")
            .navigationBarBackButtonHidden(edit != nil)  // Editing, the way out is Done, which asks about unsaved changes.
            .onAppear { model.onScreen(gate) }
            .onChange(of: edit?.hasChanges == true) { model.onScreen(gate) }
            .onDisappear { gate.shows(nil, on: ObjectIdentifier(model)) }
            .onChange(of: song.id, initial: true) { model.resume(click.store.draftKey(.chart(song: song.id), onSong: song.id)) }
            .onChange(of: asking && !gone) { _, asks in
                guard asks, let unsaved = model.unsaved(in: click.store) else { return gate.saveQuestion.handle(.pageIsDone) }
                gate.saveQuestion.handle(.pageAsks(message: unsaved.message) { answer($0, unsaved) })
            }
            .onDisappear {
                guard asking else { return }
                model.leaving = nil
                gate.saveQuestion.handle(.pageIsDone)
            }
            .alert("This song was removed", isPresented: Binding(get: { model.askingAsNew || (asking && gone) }, set: { if !$0 { keepEditing() } })) {
                if model.canSaveAsNew(in: click.store) {
                    Button("Save as a new song") {
                        let leaves = model.leaving != nil
                        if model.saveAsNew(in: click.store), leaves { finishLeaving() }
                    }
                }
                if asking { Button("Discard changes", role: .destructive) { finishLeaving() } }
                Button("Keep editing", role: .cancel) { keepEditing() }
            } message: {
                Text(verbatim: RemovedSongWords.message(canSave: model.canSaveAsNew(in: click.store)))
            }
            // Without unsaved changes there is nothing to ask: Done or Edit as text goes straight out.
            .onChange(of: model.leaving) { _, how in
                if how != nil, edit?.hasChanges != true { finishLeaving() }
            }
            // Edit as text: today's editor, over the chart, for pasting a whole song or adding sections.
            .plPush(isPresented: $textEditorShown) {
                SongEditorScreen(songID: song.id).showsDraft(click.store.draftKey(.text(song: song.id), onSong: song.id))
            }
            // A recording belongs to the song on screen: leaving the page stops it, but not for the text editor, which is the same song.
            .onDisappear { if !textEditorShown { recording.handle(.shown(songID: nil)) } }
    }

    private var asking: Bool { model.leaving != nil && edit?.hasChanges == true }
    private var gone: Bool { edit?.isGone(stored: click.store.song(song.id)) == true }

    private func answer(_ picked: SaveQuestion.Answer, _ unsaved: SaveQuestion.Work) {
        switch picked {
        case .save:
            _ = unsaved.save?()
            if !model.askingAsNew { finishLeaving() }
        case .discard: finishLeaving()
        case .keepEditing: model.leaving = nil
        }
    }

    private func keepEditing() {
        model.leaving = nil
        model.askingAsNew = false
    }

    private func finishLeaving() {
        let how = model.leaving
        model.endEdit()
        model.leaving = nil
        if how == .text { textEditorShown = true }
    }
}
