import Foundation

/// One sitting in the song editor (PRD 6.1 B): which song it opened on, the draft it opened with, and whether what is typed since is unsaved.
/// The mode is fixed at open, so a song removed while the editor is open never turns it into a new-song editor, and `handle(_:)` is the only
/// place the phase changes. The draft itself stays a plain value the screen binds its fields to; the session compares it with the opening draft.
public struct SongEditorSession: Equatable, Sendable {
    /// What the editor was opened for: a new song, or the song with this id (the id it had at open; `Store.currentSongID` follows a rename).
    public enum Mode: Equatable, Sendable {
        case new
        case edit(String)
    }

    public enum Phase: Equatable, Sendable {
        /// Nothing typed since open (or since the last save).
        case pristine
        /// The draft differs from the one the editor opened with.
        case edited
        /// Restore was tapped over typed changes: the picked version waits for the answer.
        case askingToRestore(SongEditorDraft)
        /// Save was tapped for a song that was removed while the editor was open: saving would make a new song.
        case askingToSaveAsNew
        /// Saved as a new song; the editor is about to give way to the song's page.
        case saved
    }

    public enum Event: Equatable, Sendable {
        /// The screen's draft changed (typing, a pick, a section added).
        case changed(SongEditorDraft)
        /// Restore was tapped on a saved version.
        case restore(SongEditorDraft)
        case restoreConfirmed
        /// Save was tapped; `songThere` says whether the song the editor opened on is still in the library.
        case save(songThere: Bool)
        case saveAsNewConfirmed
        /// The question was answered with Keep editing.
        case keepEditing
        /// The write was done (the song was saved).
        case written
    }

    public enum Effect: Equatable, Sendable {
        /// Put this draft in the screen's fields.
        case replaceDraft(SongEditorDraft)
        /// Write the song: over the one the editor opened on, or as a new song.
        case write(asNew: Bool)
    }

    public let mode: Mode
    public private(set) var opening: SongEditorDraft
    public private(set) var phase: Phase = .pristine
    private var current: SongEditorDraft

    public init(mode: Mode, opening: SongEditorDraft) {
        self.mode = mode
        self.opening = opening
        current = opening
    }

    /// The draft the sitting last heard of.
    public var draft: SongEditorDraft { current }

    /// Typed or picked changes that leaving would lose.
    public var hasUnsavedWork: Bool {
        switch phase {
        case .edited, .askingToRestore, .askingToSaveAsNew: true
        case .pristine, .saved: false
        }
    }

    public var isAskingToRestore: Bool { if case .askingToRestore = phase { true } else { false } }
    public var isAskingToSaveAsNew: Bool { phase == .askingToSaveAsNew }

    /// The one place the phase changes.
    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .changed(let draft):
            current = draft
            if phase == .pristine || phase == .edited { phase = draft == opening ? .pristine : .edited }
            return []
        case .restore(let version):
            guard phase == .pristine || phase == .edited else { return [] }
            if phase == .edited {
                phase = .askingToRestore(version)
                return []
            }
            return [.replaceDraft(version)]
        case .restoreConfirmed:
            guard case .askingToRestore(let version) = phase else { return [] }
            phase = .edited
            return [.replaceDraft(version)]
        case .save(let songThere):
            guard phase == .pristine || phase == .edited else { return [] }
            switch mode {
            case .new: return [.write(asNew: true)]
            case .edit:
                if songThere { return [.write(asNew: false)] }
                phase = .askingToSaveAsNew
                return []
            }
        case .saveAsNewConfirmed:
            guard phase == .askingToSaveAsNew else { return [] }
            phase = .edited
            return [.write(asNew: true)]
        case .keepEditing:
            if phase == .askingToSaveAsNew || isAskingToRestore { phase = current == opening ? .pristine : .edited }
            return []
        case .written:
            phase = .saved
            return []
        }
    }
}
