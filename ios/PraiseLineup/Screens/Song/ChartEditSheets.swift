import ChordKit
import Domain
import SwiftUI

/// What a chord picker picks for (PLS-112): a chord this person plays in the team's place, the chord the team's chart changes to, or one
/// added over a word.
enum ChartChordPick: Hashable {
    case playAnother(ChartChordTarget)
    case change(ChartChordTarget)
    case add(ChartWordTarget)
    /// A chord this person added, changed to another (PLS-171).
    case changeAdded(ChartChordTarget)

    var title: String {
        switch self {
        case .playAnother: "Play another chord"
        case .change, .changeAdded: "Change chord"
        case .add: "Add a chord here"
        }
    }

    /// The chord the pick replaces, as written, if any.
    var current: String? {
        switch self {
        case .playAnother(let t), .change(let t), .changeAdded(let t): t.chord
        case .add: nil
        }
    }

    /// The word a chord is added over: the picker offers to fix it.
    var word: ChartWordTarget? { if case .add(let w) = self { w } else { nil } }

    var id: String {
        switch self {
        case .playAnother(let t): "play-\(t.anchor.id)"
        case .change(let t): "change-\(t.anchor.id)"
        case .changeAdded(let t): "change-added-\(t.anchor.id)-\(t.offset)"
        case .add(let w): "add-\(w.anchor.id)-\(w.offset)"
        }
    }
}

extension InkAnchor {
    var id: String { "\(section)-\(line)-\(segment)" }
}

/// The menu of a chord tapped in edit mode. Just for me: Hide for me, Strike through for me, Play another chord, and Back to the team's chord once
/// it is marked. For everyone: Change chord, Move to another word and Remove chord.
struct ChordMenuSheet: View {
    let target: ChartChordTarget
    let isBand: Bool
    /// The chord as the chart spells it, and the team's chord where this person plays another.
    let shown: String
    let teamShown: String
    /// The word under the chord.
    let word: String
    let scope: ChartEditSession.Scope
    var onHide: () -> Void
    var onStrike: () -> Void
    var onPlayAnother: () -> Void
    var onBack: () -> Void
    var onChange: () -> Void
    var onMove: () -> Void
    var onRemove: () -> Void
    var onRemoveAdded: () -> Void
    var onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PLSheetContent(title: word.isEmpty ? shown : String(localized: "\(shown) over “\(word)”"), onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                PLFont.sansText(hint, .subhead, typeSize: typeSize).plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4)
                PLListGroup(inset: false, separatorInset: 58) {
                    if target.mark == .added {
                        // A chord this person added is theirs alone, on either side.
                        PLListRow(icon: "swap", title: "Change chord", action: onChange)
                        PLListRow(icon: "trash", tile: .danger, title: "Remove chord", destructive: true, action: onRemoveAdded)
                    } else {
                        switch scope {
                        case .me:
                            if target.mark != .hide { PLListRow(icon: "eye-off", title: "Hide for me", action: onHide) }
                            if target.mark != .strike { PLListRow(icon: "strikethrough", title: "Strike through for me", action: onStrike) }
                            PLListRow(icon: "swap", title: "Play another chord", action: onPlayAnother)
                            if target.mark != nil {
                                PLListRow(
                                    icon: "undo-2", tile: .secondary, title: isBand ? "Back to the band's chord" : "Back to the team's chord",
                                    detail: teamShown, action: onBack)
                            }
                        case .all:
                            PLListRow(icon: "swap", title: "Change chord", action: onChange)
                            PLListRow(icon: "move", title: "Move to another word", action: onMove)
                            PLListRow(icon: "trash", tile: .danger, title: "Remove chord", destructive: true, action: onRemove)
                        }
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private var hint: String {
        if target.mark == .added {
            return isBand
                ? String(localized: "Added on your chart. The rest of the band does not see it.")
                : String(localized: "Added on your chart. The rest of the team does not see it.")
        }
        switch scope {
        case .me:
            switch target.mark {
            case .hide:
                return isBand
                    ? String(localized: "Hidden on your chart. The rest of the band still sees \(teamShown).")
                    : String(localized: "Hidden on your chart. The rest of the team still sees \(teamShown).")
            case .strike:
                return isBand
                    ? String(localized: "Struck through on your chart. The rest of the band still sees \(teamShown).")
                    : String(localized: "Struck through on your chart. The rest of the team still sees \(teamShown).")
            case .added: return ""
            case .play:
                return isBand
                    ? String(localized: "You play \(shown) here. The rest of the band still sees \(teamShown).")
                    : String(localized: "You play \(shown) here. The rest of the team still sees \(teamShown).")
            case nil:
                return isBand
                    ? String(localized: "Only your chart changes. The rest of the band still sees \(shown).")
                    : String(localized: "Only your chart changes. The rest of the team still sees \(shown).")
            }
        case .all: return String(localized: "Changes everyone's chart when you save.")
        }
    }
}

/// Picks a chord: the likely ones as chips (the chord without its bass, its plain root, the song's own chords), or any chord typed, such as Dsus4.
/// Chords are spelled as this person's chart shows them; the caller writes the pick back in the song's key.
struct ChordPickerSheet: View {
    let pick: ChartChordPick
    let isBand: Bool
    /// The chord the pick stands in for, as the chart spells it.
    let shown: String?
    let suggestions: [String]
    let scope: ChartEditSession.Scope
    var onPick: (String) -> Void
    /// Adding a chord over a word: fix the word instead.
    var onEditWord: (() -> Void)?
    var onClose: () -> Void
    @Drafted("chord") private var typed = ""
    @FocusState private var typing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var typedChord: String? { ChartEditSession.typedChord(typed) }
    private var typedIsChord: Bool { typedChord != nil }

    var body: some View {
        PLSheetContent(title: pick.title, onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if let shown {
                    PLFont.sansText(hint(for: shown), .subhead, typeSize: typeSize).plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4)
                } else if case .add(let word) = pick {
                    PLFont.sansText(addHint(for: word), .subhead, typeSize: typeSize).plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4)
                }
                if !suggestions.isEmpty {
                    PLFlowLayout(alignment: .center, spacing: 8, lineSpacing: 8) {
                        ForEach(suggestions, id: \.self) { chord in
                            Button {
                                onPick(chord)
                            } label: {
                                PLFont.sansText(chord, 700, 17, relativeTo: .body, typeSize: typeSize).foregroundStyle(PLColor.chord)
                                    .padding(.horizontal, 14).frame(minHeight: PLLayout.hitMin)
                                    .background(PLColor.accentSoft, in: Capsule())
                            }
                            .buttonStyle(PLPressStyle())
                            .accessibilityLabel("Chord \(chord)")
                        }
                    }
                }
                HStack(spacing: PLSpace.s3) {
                    PLTextField(
                        placeholder: "Any chord, like Dsus4", text: $typed,
                        error: typed.isEmpty || typedIsChord ? nil : String(localized: "Not a chord the chart can show")
                    )
                    .focused($typing)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { if let typedChord { onPick(typedChord) } }
                    PLButton(title: "Use", size: .md) { if let typedChord { onPick(typedChord) } }
                        .disabled(!typedIsChord)
                        .fixedSize()
                }
                if let onEditWord {
                    PLButton(title: "Edit the word", variant: .secondary, icon: "pencil", action: onEditWord)
                }
            }
            .padding(.top, 2)
        }
        .onAppear { typing = true }
    }

    private func addHint(for word: ChartWordTarget) -> String {
        let over = word.word
        switch scope {
        case .all:
            return word.chord == nil
                ? String(localized: "Over “\(over)”. Everyone sees it once you save.")
                : String(localized: "Over “\(over)”, in place of its chord. Everyone sees it once you save.")
        case .me:
            return word.chord == nil || word.mark == .added
                ? String(localized: "Over “\(over)”. Only your chart changes.")
                : isBand
                    ? String(localized: "Over “\(over)”, in place of the band's chord. Only your chart changes.")
                    : String(localized: "Over “\(over)”, in place of the team's chord. Only your chart changes.")
        }
    }

    private func hint(for shown: String) -> String {
        switch pick {
        case .playAnother:
            isBand
                ? String(localized: "On your chart, in the band's \(shown). The rest of the band still sees \(shown).")
                : String(localized: "On your chart, in the team's \(shown). The rest of the team still sees \(shown).")
        case .change:
            isBand
                ? String(localized: "In the band's chart, in place of \(shown). Saves for everyone.")
                : String(localized: "In the team's chart, in place of \(shown). Saves for everyone.")
        case .changeAdded:
            isBand
                ? String(localized: "On your chart, in place of \(shown). The rest of the band does not see it.")
                : String(localized: "On your chart, in place of \(shown). The rest of the team does not see it.")
        case .add: ""
        }
    }
}

/// Edits one word of the lyrics, for everyone.
struct WordEditSheet: View {
    let word: ChartWordTarget
    var onSave: (String) -> Void
    var onClose: () -> Void
    @Drafted private var text: String
    @FocusState private var typing: Bool

    init(word: ChartWordTarget, onSave: @escaping (String) -> Void, onClose: @escaping () -> Void) {
        self.word = word
        self.onSave = onSave
        self.onClose = onClose
        _text = Drafted(wrappedValue: word.word, "word")
    }

    private var canSave: Bool {
        let cleaned = ChartEditSession.typedWord(text)
        return !cleaned.isEmpty && cleaned != word.word
    }

    var body: some View {
        PLSheetContent(title: "Edit the word", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                Text("The chord over it stays where it is. Saves for everyone.").plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4)
                HStack(spacing: PLSpace.s3) {
                    PLTextField(placeholder: "Word", text: $text).focused($typing)
                        .autocorrectionDisabled().submitLabel(.done)
                        .onSubmit { if canSave { onSave(text) } }
                    PLButton(title: "Use", size: .md) { onSave(text) }.disabled(!canSave).fixedSize()
                }
            }
            .padding(.top, 2)
        }
        .onAppear { typing = true }
    }
}

/// The versions of everyone's chart, newest first, each with Restore: the version comes into the editor until Save. A song on the server
/// lists the server's saved versions, the same on every device, with the versions this device kept for a sync conflict; a song not on the
/// server lists the versions saved on this device. Nothing is listed until the first answer. When the server cannot be reached, the sheet
/// says so and offers Try again, and still lists the versions this device kept for a sync conflict.
struct VersionsSheet: View {
    let isBand: Bool
    let deviceVersions: [SongRevision]
    var loadServer: () async -> ServerVersions = { .notOnServer }
    var onRestore: (SongRevision) -> Void
    var onClose: () -> Void
    @State private var load = VersionsLoad.loading
    @State private var attempt = 0

    var body: some View {
        PLSheetContent(title: "Versions of everyone's chart", onClose: onClose) {
            switch load {
            case .loading:
                note("Looking for saved versions…")
            case .unreachable(let kept):
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    note("The server could not be reached, so the saved versions could not be loaded.")
                    PLButton(title: "Try again", variant: .tinted, size: .sm) {
                        load = load.after(.retry)
                        attempt += 1
                    }.padding(.horizontal, 4)
                    if !kept.isEmpty { list(kept) }
                }
            case .shown(let versions):
                if versions.isEmpty {
                    note("No saved versions yet. Each Save for everyone keeps one.")
                } else {
                    list(versions)
                }
            }
        }
        .task(id: attempt) {
            load = load.after(.answered(await loadServer(), device: deviceVersions))
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4).padding(.top, 2)
    }

    private func list(_ versions: [SongRevision]) -> some View {
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text(
                isBand
                    ? "Restore puts a version in the editor. Nothing changes for the band until you save."
                    : "Restore puts a version in the editor. Nothing changes for the team until you save."
            ).plText(.subhead, color: PLColor.textSecondary).padding(.horizontal, 4)
            PLListGroup(inset: false) {
                ForEach(versions) { version in
                    PLListRow(
                        title: version.number.map { String(localized: "Version \($0)") } ?? String(localized: "Kept from a sync conflict"),
                        subtitle: version.date?.formatted(date: .abbreviated, time: .shortened)
                    ) {
                        PLButton(title: "Restore", variant: .tinted, size: .sm) { onRestore(version) }
                            .accessibilityLabel(
                                version.number.map { String(localized: "Restore version \($0)") }
                                    ?? String(localized: "Restore the version kept from a sync conflict"))
                    }
                }
            }
        }
        .padding(.top, 2)
    }
}

/// Where the Versions sheet stands. No rows show until the first answer, so a row never changes under the finger. An unreachable server
/// keeps the versions this device kept for a sync conflict, which the server never held; Try again goes back to loading.
enum VersionsLoad: Equatable {
    case loading
    case shown([SongRevision])
    case unreachable([SongRevision])

    enum Event {
        case answered(ServerVersions, device: [SongRevision])
        case retry
    }

    func after(_ event: Event) -> VersionsLoad {
        switch (self, event) {
        case (.loading, .answered(let answer, let device)):
            switch answer {
            case .list(let server): .shown(SongRevision.merged(server: server, device: device))
            case .notOnServer: .shown(device)
            case .unreachable: .unreachable(SongRevision.merged(server: [], device: device))
            }
        case (.unreachable, .retry): .loading
        default: self
        }
    }
}
