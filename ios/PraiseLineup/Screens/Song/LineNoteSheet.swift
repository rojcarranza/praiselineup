import Domain
import SwiftUI

/// A typed note on a line or a section's heading (PRD Q17): the person's own, which only they see, and what a leader shared there. A leader
/// opening a song from a date can share the note with everyone playing that date.
struct LineNoteSheet: View {
    /// "this line" or the section's name, for the title and the field.
    let place: String
    let existing: String
    /// Notes teammates' shared here, as the chart shows them.
    let shared: [LineNote]
    /// Whether everything in the field is already shared with the team.
    let wasShared: Bool
    /// Whether the team sees any of it. Save then stops the sharing even with nothing typed.
    let teamSees: Bool
    /// The words for who is told; nil when this person cannot share (a member, or a song not on a lineup the server has).
    let shareTitle: String?
    var onSave: (_ text: String, _ shared: Bool) -> Void
    var onDelete: () -> Void
    var onClose: () -> Void
    @Drafted private var text: String
    @Drafted private var share: Bool
    @Environment(\.plSheetLock) private var lock
    @FocusState private var typing: Bool

    init(
        place: String, existing: String, shared: [LineNote], wasShared: Bool, teamSees: Bool, shareTitle: String?,
        onSave: @escaping (String, Bool) -> Void, onDelete: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        self.place = place
        self.existing = existing
        self.shared = shared
        self.wasShared = wasShared
        self.teamSees = teamSees
        self.shareTitle = shareTitle
        self.onSave = onSave
        self.onDelete = onDelete
        self.onClose = onClose
        _text = Drafted(wrappedValue: existing, "text")
        _share = Drafted(wrappedValue: wasShared, "share")
    }

    private var cleaned: String { LineNotes.cleaned(text) }
    private var tooLong: Bool { LineNotes.tooLong(text) }
    private var stopsSharing: Bool { shareTitle != nil && teamSees && !share }
    private var canSave: Bool { !cleaned.isEmpty && !tooLong && (cleaned != existing || share != wasShared || stopsSharing) }

    var body: some View {
        PLSheetContent(title: String(localized: "Note on \(place)"), onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                ForEach(Array(shared.enumerated()), id: \.offset) { _, note in
                    PLCard(variant: .tint) {
                        Text(LineNotes.shownText(note)).plText(.callout, color: PLColor.accentSoftText).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                PLTextField(
                    placeholder: "Softly here", text: $text, helper: "Only you see it.",
                    error: tooLong ? String(localized: "Make it \(LineNote.limit) characters or fewer") : nil, multiline: true, rows: 2
                )
                .focused($typing)
                .accessibilityIdentifier("line-note-field")
                if let shareTitle {
                    PLListGroup(inset: false) {
                        PLListRow(title: shareTitle, subtitle: "Everyone playing this date sees it, with your name") {
                            PLSwitch(isOn: $share, label: shareTitle)
                        }
                    }
                }
                HStack(spacing: PLSpace.s3) {
                    if !existing.isEmpty {
                        PLButton(title: "Delete", variant: .destructive, size: .md, action: onDelete).fixedSize().disabled(lock != nil)
                    }
                    PLButton(title: "Save", size: .md, full: true) { onSave(cleaned, share && shareTitle != nil) }
                        .disabled(!canSave || lock != nil)
                        .accessibilityIdentifier("line-note-save")
                }
            }
            .padding(.top, 2)
        }
        .onAppear { typing = true }
    }
}
