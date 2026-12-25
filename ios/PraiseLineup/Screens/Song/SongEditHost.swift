import Domain
import SwiftUI

/// What Edit chart asks of the page around the chart: its title and its way out (Done, which asks about unsaved changes), the Save your
/// changes question, and the text editor Edit as text opens. Owns whether that editor is shown.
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
            .holdsUnsavedWork(.chartEdit, edit?.hasChanges == true, in: gate)
            // An alert, not a dialog: a dialog opens as a popover over the chart and leaves out Keep editing.
            .alert("Save your changes?", isPresented: Binding(get: { asking }, set: { if !$0 { model.leaving = nil } })) {
                Button("Save") {
                    model.save(in: click.store)
                    finishLeaving()
                }
                Button("Discard changes", role: .destructive) { finishLeaving() }
                Button("Keep editing", role: .cancel) { model.leaving = nil }
            } message: {
                let msg =
                    edit?.songChanged == true
                    ? String(localized: "You changed everyone's chart and have not saved.") : String(localized: "You changed the chart and have not saved.")
                Text(msg)
            }
            // Without unsaved changes there is nothing to ask: Done or Edit as text goes straight out.
            .onChange(of: model.leaving) { _, how in
                if how != nil, edit?.hasChanges != true { finishLeaving() }
            }
            // Edit as text: today's editor, over the chart, for pasting a whole song or adding sections.
            .navigationDestination(isPresented: $textEditorShown) { SongEditorScreen(songID: song.id) }
            // A recording belongs to the song on screen: leaving the page stops it, but not for the text editor, which is the same song.
            .onDisappear { if !textEditorShown { recording.handle(.shown(songID: nil)) } }
    }

    private var asking: Bool { model.leaving != nil && edit?.hasChanges == true }

    private func finishLeaving() {
        let how = model.leaving
        model.endEdit()
        model.leaving = nil
        if how == .text { textEditorShown = true }
    }
}
