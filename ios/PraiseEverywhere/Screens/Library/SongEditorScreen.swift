import SwiftUI
import UniformTypeIdentifiers

/// The song editor (PRD 6.1 B, wireframe screen 12): type or paste ChordPro with a live preview, fill the required credits,
/// and save; a saved song keeps its revision history on this device, each one restorable into the editor.
struct SongEditorScreen: View {
    /// nil writes a new song; an id edits that song (never a starter hymn).
    var songID: String?
    /// A song not saved yet that the editor opens filled in with, such as one read off a picture; saving makes it a new song.
    var starting: Song?
    /// Paste chords and lyrics (PRD 6.1 J): the chart field takes chords-above-words text and the chart is made from it.
    var pasting = false
    /// Where a new song goes once saved (its chart); an edited song goes back to where it was opened.
    var onSaved: (Song) -> Void = { _ in }

    @Environment(ChurchStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var draft = SongEditorDraft()
    @State private var seeded = false
    @State private var pastedText = ""
    @State private var width: CGFloat = 0
    @FocusState private var typing: Bool

    /// Read by the id the song goes by now: the song's first save can be answered while the editor is open, and this is still that song.
    private var existing: Song? { songID.flatMap { store.song(store.currentSongID($0)) } }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }

    var body: some View {
        ScrollView {
            if wide {
                HStack(alignment: .top, spacing: PESpace.s6) {
                    VStack(alignment: .leading, spacing: PESpace.s6) { eyebrow; chartEditor; credits; history }.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: PESpace.s6) { preview }.frame(maxWidth: .infinity)
                }
                .padding(.horizontal, PELayout.screenMarginIPad).padding(.bottom, PESpace.s9)
            } else {
                VStack(alignment: .leading, spacing: PESpace.s6) { eyebrow; chartEditor; preview; credits; history }
                    .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .scrollDismissesKeyboard(.interactively)
        .peScreenBackground(takesTyping: true)
        .navigationTitle(pasting ? "Paste chords and lyrics" : "Song editor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PEButton(title: "Save", size: .sm, action: save).disabled(!draft.isComplete)
                    .fixedSize() // the bar offers the pill less width than "Save" needs and it wrapped to two lines; a pill keeps its own width
            }
            // The design's plain green pill, not a pill inside the bar's glass capsule.
            .sharedBackgroundVisibility(.hidden)
        }
        .onAppear(perform: seed)
    }

    private func seed() {
        guard !seeded else { return }
        seeded = true
        if let existing {
            draft = SongEditorDraft(song: existing)
        } else if let starting {
            draft = SongEditorDraft(song: starting)
        } else if pasting, LaunchState.current["editor"] == "pasted" {
            // Pictures: Amazing Grace as a chord sheet, with one line the app cannot read.
            pastedText = "Verse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\nG            Em          D\nThat saved a wretch like me\nG  C  D  repeat"
            draft.title = "Amazing Grace"; draft.writers = "John Newton"; draft.copyright = "Public domain"
        } else if LaunchState.current["editor"] == "sample" {
            // Pictures and tests: PRD 7.5's Amazing Grace pasted, the copyright line filled.
            draft.paste(SongEditorDraft.sampleChordPro)
            draft.copyright = "Public domain"
        }
    }

    private func save() {
        typing = false
        let id = existing?.id ?? store.newSongID(ccli: draft.ccli, title: draft.title)
        let song = draft.song(existing: existing, id: id)
        store.saveEdited(song)
        if existing == nil { onSaved(song) } else { dismiss() }
    }

    // MARK: Pieces

    private var eyebrow: some View {
        Text(existing.map { "Editing · \($0.title)" } ?? (pasting ? "New song, pasted" : "New song")).peText(.overline, color: PEColor.accent)
    }

    private var chartEditor: some View {
        VStack(alignment: .leading, spacing: PESpace.s3) {
            Text("Chart").peText(.footnote, color: PEColor.textSecondary)
            PEFlowLayout(alignment: .center, spacing: 6) {
                PasteButton(payloadType: String.self) { strings in
                    if let pasted = strings.first { if pasting { pastedText = pasted } else { draft.paste(pasted) } }
                }
                    .buttonBorderShape(.capsule).tint(PEColor.accent).labelStyle(.titleAndIcon)
                    .accessibilityIdentifier("paste-chordpro")
                if !pasting {
                    sectionChip("Verse") { draft.addSection("verse") }
                    sectionChip("Chorus") { draft.addSection("chorus") }
                    sectionChip("Bridge") { draft.addSection("bridge") }
                }
            }
            TextEditor(text: pasting ? $pastedText : $draft.text)
                .font(PEText.mono.font)
                .foregroundStyle(PEColor.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .scrollContentBackground(.hidden)
                .focused($typing)
                .accessibilityLabel("Chart")
                .accessibilityIdentifier("chart-editor")
                .frame(minHeight: 220)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(typing ? PEColor.accent : PEColor.borderSubtle, lineWidth: typing ? 1.5 : 1)
                }
                .overlay(alignment: .topLeading) {
                    if (pasting ? pastedText : draft.text).isEmpty {
                        Text(pasting ? "Paste chords and lyrics, with the chords on the line above the words they sit over."
                                     : "Type or paste ChordPro: chords in square brackets, like [G]grace, above the words they sit on.")
                            .font(PEText.mono.font).foregroundStyle(PEColor.textTertiary)
                            .padding(.horizontal, 15).padding(.vertical, 16).allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .onChange(of: draft.text) { _, _ in draft.textChanged() }
                .onChange(of: pastedText) { _, pasted in draft.paste(replacing: ChordsAboveWords.convert(pasted).chordPro) }
            if pasting {
                Text("Labels such as Verse 1 and Chorus become sections. A line of chords alone stays a chord line.")
                    .peText(.caption, color: PEColor.textSecondary)
                if !unreadable.isEmpty {
                    PECard {
                        VStack(alignment: .leading, spacing: PESpace.s2) {
                            Text("\(unreadable.count) line\(unreadable.count == 1 ? "" : "s") the app could not read as chords").peText(.footnote, color: PEColor.warning)
                            ForEach(Array(unreadable.enumerated()), id: \.offset) { _, line in Text(line).font(PEText.mono.font).foregroundStyle(PEColor.textPrimary) }
                        }
                    }
                    .accessibilityIdentifier("unreadable-lines")
                }
            } else {
                Text("{start_of_verse: Verse 1} and {end_of_verse} mark a section; {comment: softly here} adds a note.")
                    .peText(.caption, color: PEColor.textSecondary)
            }
        }
    }

    private var unreadable: [String] { pasting ? ChordsAboveWords.convert(pastedText).unreadable : [] }

    private func sectionChip(_ kind: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                PEIcon(name: "plus", size: 13, color: PEColor.textPrimary)
                Text(kind).font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textPrimary)
            }
            .padding(.horizontal, 12).frame(minHeight: 32).background(PEColor.surfaceSunken, in: Capsule())
            .frame(minHeight: PELayout.hitMin).contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle()).accessibilityLabel("Add \(kind.lowercased())")
    }

    private var preview: some View {
        PECard {
            VStack(alignment: .leading, spacing: PESpace.s4) {
                Text("Live preview").peText(.footnote, color: PEColor.textSecondary)
                Text(draft.title.isEmpty ? "Untitled" : draft.title).peText(.displayS)
                Text("Key of \(draft.key) · \(draft.time) · \(draft.bpm) BPM").peText(.footnote, color: PEColor.textSecondary)
                if draft.hasChart {
                    PEChordChart(sections: draft.chart.sections, size: 16, credits: previewCredits)
                } else {
                    Text("The chart shows here as you type.").peText(.body, color: PEColor.textSecondary)
                }
            }
        }
        .accessibilityIdentifier("live-preview")
    }

    private var previewCredits: [String] {
        var lines = [draft.writers, draft.copyright].filter { !$0.isEmpty }
        if !draft.ccli.isEmpty { lines.append("CCLI Song #\(draft.ccli)") }
        return lines
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: PESpace.s4) {
            Text("Required credits").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
                .padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            PETextField(label: "Title", placeholder: "Amazing Grace", text: $draft.title, helper: required(draft.title))
            PETextField(label: "Writers", placeholder: "John Newton", text: $draft.writers, helper: required(draft.writers, draft.requiresWriters))
            PETextField(label: "Copyright line", placeholder: "Public domain, or © and the publisher", text: $draft.copyright,
                        helper: required(draft.copyright, draft.requiresCopyright))
            if !store.words.isBand {
                PETextField(label: "CCLI song number", placeholder: "22025", text: $draft.ccli, helper: "Leave it empty for a public domain song.")
            }
            HStack(alignment: .top, spacing: PESpace.s4) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Key").peText(.footnote, color: PEColor.textSecondary)
                    keyPicker
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Time").peText(.footnote, color: PEColor.textSecondary)
                    PESegmentedControl(draft.timeOptions, selection: $draft.time)
                }
                .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Tempo").peText(.footnote, color: PEColor.textSecondary)
                PEStepper(value: $draft.bpm, unit: "BPM", range: 30...300).accessibilityIdentifier("editor-tempo")
            }
        }
    }

    /// An empty credit the song never had is not asked for: a chord sheet often has no writers or copyright line.
    private func required(_ value: String, _ isRequired: Bool = true) -> String? {
        guard value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return isRequired ? "Required" : "The song came without one. Add it if you know it."
    }

    private var keyPicker: some View {
        Menu {
            ForEach(KeyNames.all, id: \.self) { k in Button(k) { draft.key = k } }
        } label: {
            HStack(spacing: 6) {
                Text(draft.key).peText(.subhead)
                Spacer(minLength: 0)
                PEIcon(name: "chevrons-up-down", size: 14, color: PEColor.textSecondary)
            }
            .padding(.horizontal, 12).frame(minHeight: PELayout.hitMin)
            .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PERadius.md, style: .continuous).strokeBorder(PEColor.borderSubtle))
        }
        .accessibilityLabel("Key, \(draft.key)")
    }

    @ViewBuilder private var history: some View {
        if let existing {
            let revisions = store.revisions(of: existing.id)
            if !revisions.isEmpty {
                PEListGroup(header: "Revision history", inset: false) {
                    ForEach(revisions) { revision in
                        HStack(spacing: PESpace.s4) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(revision.date.formatted(date: .abbreviated, time: .shortened)).peText(.body)
                                Text("\(revision.song.chart.sections.count) section\(revision.song.chart.sections.count == 1 ? "" : "s") · key of \(revision.song.key) · \(revision.song.bpm) BPM")
                                    .peText(.footnote, color: PEColor.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            PEButton(title: "Restore", variant: .secondary, size: .sm, icon: "rotate-ccw") { draft = SongEditorDraft(song: revision.song) }
                                .accessibilityLabel("Restore the version saved \(revision.date.formatted(date: .abbreviated, time: .shortened))")
                        }
                        .padding(.horizontal, PESpace.s6).padding(.vertical, PESpace.s4).frame(minHeight: PELayout.rowHeight)
                    }
                }
            }
        }
    }
}
