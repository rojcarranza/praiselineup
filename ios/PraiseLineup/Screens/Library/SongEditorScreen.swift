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
    /// Where a new song goes: given by the picture check's review, else what the store holds when the editor opens (`startedFor`).
    var target: AddTarget?
    /// Where a new song goes once saved (its chart); an edited song goes back to where it was opened.
    var onSaved: (Song) -> Void = { _ in }
    /// Set when the editor is the picture check's, which has no Back: a Cancel in the bar asks about typed changes itself, then calls this.
    var cancelsWith: (() -> Void)?

    @Environment(ChurchStore.self) private var store
    @Environment(LeaveGate.self) private var gate
    @Environment(\.dismiss) private var dismiss
    /// False at the root of the iPad Library's detail column, which has no Back: there the Library and sidebar taps ask instead.
    @Environment(\.isPresented) private var pushed
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft = SongEditorDraft()
    /// This sitting: its mode is fixed when the editor opens, and it says whether typed changes are unsaved (`SongEditorSession`).
    @State private var session = SongEditorSession(mode: .new, opening: SongEditorDraft())
    @State private var cancelling = false
    @State private var seeded = false
    /// Where a new song goes, taken when the editor opened so a plus tap beside it cannot change it.
    @State private var startedFor: AddTarget = .mine
    @State private var pastedText = ""
    @State private var width: CGFloat = 0
    @State private var detectingKey = false
    /// A tag typed but not added yet; Save adds it.
    @State private var typedTag = ""
    /// The tags the library's other songs have, read once when the editor opens rather than on every key typed.
    @State private var otherTags: [String] = []
    @FocusState private var typing: Bool

    /// Read by the id the song goes by now: the song's first save can be answered while the editor is open, and this is still that song.
    private var existing: Song? { songID.flatMap { store.song(store.currentSongID($0)) } }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }
    /// Typed changes in an editor that was pushed: its Back asks first.
    private var asksOnBack: Bool { session.hasUnsavedWork && cancelsWith == nil && pushed }

    var body: some View {
        ScrollView {
            if wide {
                HStack(alignment: .top, spacing: PLSpace.s6) {
                    VStack(alignment: .leading, spacing: PLSpace.s6) {
                        eyebrow
                        chartEditor
                        beatsEditor
                        credits
                        history
                    }.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: PLSpace.s6) { preview }.frame(maxWidth: .infinity)
                }
                .padding(.horizontal, PLLayout.screenMarginIPad).padding(.bottom, PLSpace.s9)
            } else {
                VStack(alignment: .leading, spacing: PLSpace.s6) {
                    eyebrow
                    chartEditor
                    beatsEditor
                    preview
                    credits
                    history
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .scrollDismissesKeyboard(.interactively)
        .plScreenBackground(takesTyping: true)
        .navigationTitle(pasting ? "Paste chords and lyrics" : "Song editor")
        .navigationBarTitleDisplayMode(.inline)
        // With typed changes the way out is the Back below, which asks first (as Done does in Edit chart); that also keeps swipe-back from dropping them.
        .navigationBarBackButtonHidden(asksOnBack)
        .toolbar {
            if asksOnBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        gate.request { dismiss() }
                    } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .accessibilityIdentifier("editor-back")
                }
            }
            if cancelsWith != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { if session.hasUnsavedWork { cancelling = true } else { cancelsWith?() } }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                PLButton(title: "Save", size: .sm, action: save).disabled(!draft.isComplete)
                    .fixedSize()  // the bar offers the pill less width than "Save" needs and it wrapped to two lines; a pill keeps its own width
            }
            // The design's plain green pill, not a pill inside the bar's glass capsule.
            .sharedBackgroundVisibility(.hidden)
        }
        .onAppear(perform: seed)
        .onChange(of: draft) { _, now in send(.changed(now)) }
        .holdsUnsavedWork(.songEditor, session.hasUnsavedWork && cancelsWith == nil, in: gate)
        .alert("Discard your changes?", isPresented: Binding(get: { session.isAskingToRestore }, set: { if !$0 { send(.keepEditing) } })) {
            Button("Restore this version", role: .destructive) { send(.restoreConfirmed) }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Restoring replaces what you typed in this editor.")
        }
        .alert("This song was removed", isPresented: Binding(get: { session.isAskingToSaveAsNew }, set: { if !$0 { send(.keepEditing) } })) {
            Button("Save as a new song") { send(.saveAsNewConfirmed) }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("The song you opened is no longer in the library. Saving makes a new song.")
        }
        .alert("Discard your changes?", isPresented: $cancelling) {
            Button("Discard changes", role: .destructive) { cancelsWith?() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("What you typed in this editor is not saved.")
        }
        .plSheet(isPresented: $detectingKey, detent: .large) {
            KeyDetectionSheet(
                song: draft.song(existing: existing, id: existing?.id ?? "key-detection"),
                use: { draft.originalKey = $0 }, close: { detectingKey = false })
        }
    }

    private func seed() {
        guard !seeded else { return }
        seeded = true
        startedFor = target ?? store.addTarget
        otherTags = SongTags.all(in: store.songs.filter { $0.id != existing?.id })
        if let existing {
            draft = SongEditorDraft(song: existing)
        } else if let starting {
            draft = SongEditorDraft(song: starting)
        } else if pasting, LaunchState.current["editor"] == "pasted" {
            // Pictures: Amazing Grace as a chord sheet, with one line the app cannot read.
            pastedText =
                "Verse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\nG            Em          D\nThat saved a wretch like me\nG  C  D  repeat"
            draft.title = "Amazing Grace"
            draft.writers = "John Newton"
            draft.copyright = "Public domain"
        } else if LaunchState.current["editor"] == "sample" {
            // Pictures and tests: PRD 7.5's Amazing Grace pasted, the copyright line filled.
            draft.paste(SongEditorDraft.sampleChordPro)
            draft.copyright = "Public domain"
        }
        session = SongEditorSession(mode: songID.map { .edit(store.currentSongID($0)) } ?? .new, opening: draft)
    }

    /// Every move of the sitting goes through the session; what it asks for is done here.
    private func send(_ event: SongEditorSession.Event) {
        for effect in session.handle(event) {
            switch effect {
            case .replaceDraft(let version): draft = version
            case .write(let asNew): write(asNew: asNew)
            }
        }
    }

    private func save() {
        typing = false
        send(.save(songThere: existing != nil))
    }

    private func write(asNew: Bool) {
        draft.addTag(typedTag)
        typedTag = ""
        let target = asNew ? nil : existing
        let id = target?.id ?? store.newSongID(ccli: draft.ccli, title: draft.title)
        let song = draft.song(existing: target, id: id)
        // A new song goes where the person picked when the editor opened; an edited one keeps its place.
        if songID == nil || asNew { store.addTarget = startedFor }
        store.saveEdited(song)
        send(.written)
        if asNew {
            onSaved(song)
            if songID != nil { dismiss() }
        } else {
            dismiss()
        }
    }

    // MARK: Pieces

    private var eyebrow: some View {
        Text(
            verbatim: existing.map { String(localized: "Editing · \($0.title)") }
                ?? (pasting ? String(localized: "New song, pasted") : String(localized: "New song"))
        ).plText(.overline, color: PLColor.accent)
    }

    private var chartEditor: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Chart").plText(.footnote, color: PLColor.textSecondary)
            PLFlowLayout(alignment: .center, spacing: 6) {
                PasteButton(payloadType: String.self) { strings in
                    if let pasted = strings.first { if pasting { pastedText = pasted } else { draft.paste(pasted) } }
                }
                .buttonBorderShape(.capsule).tint(PLColor.accent).labelStyle(.titleAndIcon)
                .accessibilityIdentifier("paste-chordpro")
                if !pasting {
                    sectionChip("Verse") { draft.addSection("verse") }
                    sectionChip("Chorus") { draft.addSection("chorus") }
                    sectionChip("Bridge") { draft.addSection("bridge") }
                }
            }
            TextEditor(text: pasting ? $pastedText : $draft.text)
                .font(PLText.mono.font)
                .foregroundStyle(PLColor.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .scrollContentBackground(.hidden)
                .focused($typing)
                .accessibilityLabel("Chart")
                .accessibilityIdentifier("chart-editor")
                .frame(minHeight: 220)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(typing ? PLColor.accent : PLColor.borderSubtle, lineWidth: typing ? 1.5 : 1)
                }
                .overlay(alignment: .topLeading) {
                    if (pasting ? pastedText : draft.text).isEmpty {
                        Text(
                            pasting
                                ? "Paste chords and lyrics, with the chords on the line above the words they sit over."
                                : "Type or paste ChordPro: chords in square brackets, like [G]grace, above the words they sit on."
                        )
                        .font(PLText.mono.font).foregroundStyle(PLColor.textTertiary)
                        .padding(.horizontal, 15).padding(.vertical, 16).allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .onChange(of: draft.text) { _, _ in draft.textChanged() }
                .onChange(of: pastedText) { _, pasted in draft.paste(replacing: ChordsAboveWords.convert(pasted).chordPro) }
            if pasting {
                Text("Labels such as Verse 1 and Chorus become sections. A line of chords alone stays a chord line.")
                    .plText(.caption, color: PLColor.textSecondary)
                if !unreadable.isEmpty {
                    PLCard {
                        VStack(alignment: .leading, spacing: PLSpace.s2) {
                            Text("\(unreadable.count) lines the app could not read as chords").plText(.footnote, color: PLColor.warning)
                            ForEach(Array(unreadable.enumerated()), id: \.offset) { _, line in
                                Text(line).font(PLText.mono.font).foregroundStyle(PLColor.textPrimary)
                            }
                        }
                    }
                    .accessibilityIdentifier("unreadable-lines")
                }
            } else {
                Text("{start_of_verse: Verse 1} and {end_of_verse} mark a section; {comment: softly here} adds a note.")
                    .plText(.caption, color: PLColor.textSecondary)
            }
        }
    }

    /// Beats per chord, entered once: while the click plays, the chart lights the chord being played and follows it. A line with no beats entered
    /// shows a guess from its words, a beat a syllable in whole bars, for the person to correct.
    @ViewBuilder private var beatsEditor: some View {
        let lines = pasting ? [] : draft.beatsLines
        if !lines.isEmpty {
            PLCard {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    Text("Beats per chord").plText(.footnote, color: PLColor.textSecondary).accessibilityAddTraits(.isHeader)
                    Text(
                        "How many beats each chord plays. While the click plays, the chart lights the chord being played and follows it. A line with none entered shows a guess from its words, a beat for each syllable. Tap a chord to correct it."
                    )
                    .plText(.caption, color: PLColor.textSecondary)
                    ForEach(lines) { line in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: PLSpace.s3) {
                                Text(verbatim: [line.sectionLabel, line.lyrics.isEmpty ? nil : line.lyrics].compactMap { $0 }.joined(separator: " · ")).plText(
                                    .footnote, color: PLColor.textSecondary
                                ).lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if line.entered {
                                    Button("Clear") { draft.clearBeats(section: line.section, line: line.line) }
                                        .font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accentSoftText)
                                        .frame(minHeight: PLLayout.hitMin).accessibilityIdentifier("beats-clear-\(line.id)")
                                }
                            }
                            PLFlowLayout(alignment: .center, spacing: 6) {
                                ForEach(Array(line.chords.enumerated()), id: \.offset) { index, chord in
                                    Menu {
                                        ForEach(Self.beatChoices, id: \.self) { n in
                                            Button(String(localized: "\(n) beats")) {
                                                draft.setBeats(section: line.section, line: line.line, chord: index, to: n)
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            PLFont.sansText(chord, 700, 15, relativeTo: .body, typeSize: typeSize).foregroundStyle(PLColor.chord)
                                            Text(verbatim: "\(line.beats[index])").font(PLFont.sans(600, 13, relativeTo: .footnote)).monospacedDigit()
                                                .foregroundStyle(line.entered ? PLColor.accentSoftText : PLColor.textSecondary)
                                        }
                                        .padding(.horizontal, 12).frame(minHeight: 32)
                                        .background(line.entered ? PLColor.accentSoft : PLColor.surfaceSunken, in: Capsule())
                                        .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
                                    }
                                    .accessibilityLabel("\(chord), \(String(localized: "\(line.beats[index]) beats"))")
                                    .accessibilityIdentifier("beats-\(line.id)-\(index)")
                                }
                            }
                        }
                    }
                }
            }
            // `.contain` keeps each chord's and Clear's own identifier; without it the card's identifier replaces theirs.
            .accessibilityElement(children: .contain).accessibilityIdentifier("beats-editor")
        }
    }

    /// The beats a chord can be set to: up to two bars of four, and the lengths in between that charts use.
    private static let beatChoices = [1, 2, 3, 4, 6, 8, 12, 16]

    private var unreadable: [String] { pasting ? ChordsAboveWords.convert(pastedText).unreadable : [] }

    private func sectionChip(_ kind: String, action: @escaping () -> Void) -> some View {
        let title = plLocalizedString(kind)
        let addLabel = kind == "Verse" ? String(localized: "Add verse") : kind == "Chorus" ? String(localized: "Add chorus") : String(localized: "Add bridge")
        return Button(action: action) {
            HStack(spacing: 4) {
                PLIcon(name: "plus", size: 13, color: PLColor.textPrimary)
                Text(verbatim: title).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textPrimary)
            }
            .padding(.horizontal, 12).frame(minHeight: 32).background(PLColor.surfaceSunken, in: Capsule())
            .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle()).accessibilityLabel(addLabel)
    }

    private var preview: some View {
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Live preview").plText(.footnote, color: PLColor.textSecondary)
                Text(verbatim: draft.title.isEmpty ? String(localized: "Untitled") : draft.title).plText(.displayS)
                PLFont.sansText(String(localized: "Key of \(draft.key) · \(draft.time) · \(draft.bpm) BPM"), .footnote, typeSize: typeSize)
                    .plText(.footnote, color: PLColor.textSecondary)
                if draft.hasChart {
                    PLChordChart(sections: draft.chart.sections, size: 16, credits: previewCredits)
                } else {
                    Text("The chart shows here as you type.").plText(.body, color: PLColor.textSecondary)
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
        VStack(alignment: .leading, spacing: PLSpace.s4) {
            Text("Required credits").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                .padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            PLTextField(label: "Title", placeholder: "Amazing Grace", text: $draft.title, helper: required(draft.title))
            PLTextField(label: "Writers", placeholder: "John Newton", text: $draft.writers, helper: required(draft.writers, draft.requiresWriters))
            PLTextField(
                label: "Copyright line", placeholder: "Public domain, or © and the publisher", text: $draft.copyright,
                helper: required(draft.copyright, draft.requiresCopyright))
            if !store.words.isBand {
                PLTextField(label: "CCLI song number", placeholder: "22025", text: $draft.ccli, helper: "Leave it empty for a public domain song.")
            }
            HStack(alignment: .top, spacing: PLSpace.s4) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Key").plText(.footnote, color: PLColor.textSecondary)
                    keyPicker
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Time").plText(.footnote, color: PLColor.textSecondary)
                    PLSegmentedControl(draft.timeOptions, selection: $draft.time)
                }
                .frame(maxWidth: .infinity)
            }
            originalKeyRow
            singerKeysRow
            VStack(alignment: .leading, spacing: 6) {
                Text("Tempo").plText(.footnote, color: PLColor.textSecondary)
                PLStepper(value: $draft.bpm, unit: "BPM", range: 30...300).accessibilityIdentifier("editor-tempo")
            }
            SongTagEditor(tags: $draft.tags, others: otherTags, church: !store.isJustMe && !store.words.isBand, typed: $typedTag)
        }
    }

    /// An empty credit the song never had is not asked for: a chord sheet often has no writers or copyright line.
    private func required(_ value: String, _ isRequired: Bool = true) -> String? {
        guard value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return isRequired ? String(localized: "Required") : String(localized: "The song came without one. Add it if you know it.")
    }

    /// The key of the recording the group plays along with, and a link to find it. Optional.
    private var originalKeyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Original key").plText(.footnote, color: PLColor.textSecondary)
            HStack(spacing: PLSpace.s4) {
                Menu {
                    Button("Not set") { draft.originalKey = "" }
                    ForEach(draft.originalKeyOptions, id: \.self) { k in Button(k) { draft.originalKey = k } }
                } label: {
                    HStack(spacing: 6) {
                        PLFont.sansText(originalKeyShown, .subhead, typeSize: typeSize).plText(.subhead)
                        Spacer(minLength: 0)
                        PLIcon(name: "chevrons-up-down", size: 14, color: PLColor.textSecondary)
                    }
                    .padding(.horizontal, 12).frame(minHeight: PLLayout.hitMin)
                    .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).strokeBorder(PLColor.borderSubtle))
                }
                .accessibilityLabel("Original key, \(draft.originalKey.isEmpty ? String(localized: "not set") : draft.originalKeyInMode)")
                .accessibilityIdentifier("editor-original-key")
                if let url = lookUpURL {
                    // The 44-point frame sits inside the link, so the link is as tall as the key menu beside it, not only its words.
                    Link(destination: url) {
                        Text("Look it up").font(PLFont.sans(600, 15, relativeTo: .subheadline))
                            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("editor-original-key-lookup")
                }
            }
            Text("The key of the recording you play along with. The chart can move into it with one tap.").plText(.footnote, color: PLColor.textSecondary)
            PLButton(title: "Find it from a recording", variant: .secondary, size: .sm, icon: "mic") {
                typing = false
                detectingKey = true
            }
            .disabled(draft.song(existing: existing, id: "key-detection").chart.chords.isEmpty)
            .accessibilityIdentifier("editor-original-key-detect")
        }
    }

    /// The key each singer leads the song in (PLS-328), offered in the setlist editor on a date that person leads. Singers are the
    /// group's people, members and those without the app, so Just me has none.
    @ViewBuilder private var singerKeysRow: some View {
        if !store.isJustMe {
            VStack(alignment: .leading, spacing: 6) {
                Text("Singers' keys").plText(.footnote, color: PLColor.textSecondary)
                // In the song's mode, as the song saves them: a song moved to a minor key shows its singers' keys as minor keys at once.
                ForEach(draft.singerKeys.map { $0.inMode(of: draft.key) }, id: \.name) { sung in
                    PLBesideOrUnder(spacing: PLSpace.s4, underSpacing: PLSpace.s2) {
                        Text(verbatim: sung.name).plText(.body).frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: PLSpace.s3) {
                            Menu {
                                ForEach(draft.singerKeyOptions, id: \.self) { k in Button(k) { draft.setSingerKey(sung.name, to: k) } }
                            } label: {
                                fieldLabel(sung.key).frame(width: 96)
                            }
                            .accessibilityLabel("Key for \(sung.name), \(sung.key)")
                            .accessibilityIdentifier("editor-singer-key-\(sung.name)")
                            PLIconButton(icon: "x", size: 36, label: String(localized: "Remove the key for \(sung.name)")) { draft.removeSingerKey(sung.name) }
                        }
                    }
                }
                // Singer keys name the singer, as the song's text keeps them: two members who share a name share one row.
                let names = store.assignablePeople.map(\.name).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                let unsaved = names.filter { person in !draft.singerKeys.contains { $0.isFor(person) } }
                if !unsaved.isEmpty {
                    Menu {
                        ForEach(unsaved, id: \.self) { person in
                            Menu(person) {
                                ForEach(draft.singerKeyOptions, id: \.self) { k in Button(k) { draft.setSingerKey(person, to: k) } }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            PLIcon(name: "plus", size: 16, color: PLColor.accentSoftText)
                            Text("Add a singer's key").font(PLFont.sans(600, 15, relativeTo: .body)).tracking(-0.17).foregroundStyle(PLColor.accentSoftText)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 32).background(PLColor.accentSoft, in: Capsule())
                        .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
                    }
                    .accessibilityIdentifier("editor-add-singer-key")
                }
                Text("The key each singer leads this song in. The setlist editor offers it on a date they lead.").plText(
                    .footnote, color: PLColor.textSecondary)
            }
        }
    }

    /// A menu's face: the value, then the up-and-down mark, on a field's card.
    private func fieldLabel(_ value: String) -> some View {
        HStack(spacing: 6) {
            PLFont.sansText(value, .subhead, typeSize: typeSize).plText(.subhead)
            Spacer(minLength: 0)
            PLIcon(name: "chevrons-up-down", size: 14, color: PLColor.textSecondary)
        }
        .padding(.horizontal, 12).frame(minHeight: PLLayout.hitMin)
        .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).strokeBorder(PLColor.borderSubtle))
    }

    private var originalKeyShown: String { draft.originalKey.isEmpty ? String(localized: "Not set") : draft.originalKeyInMode }

    private static func revisionLine(_ song: Song) -> String {
        String(localized: "\(song.chart.sections.count) sections") + " · " + String(localized: "key of \(song.key) · \(song.bpm) BPM")
    }

    private var lookUpURL: URL? { draft.title.isEmpty ? nil : Song.originalKeySearch(title: draft.title, writers: draft.writers) }

    private var keyPicker: some View {
        Menu {
            ForEach(draft.keyGroups, id: \.self) { group in
                Section(group.minor ? "Minor keys" : "Major keys") {
                    ForEach(group.keys, id: \.self) { k in Button(k) { draft.key = k } }
                }
            }
        } label: {
            HStack(spacing: 6) {
                PLFont.sansText(draft.key, .subhead, typeSize: typeSize).plText(.subhead)
                Spacer(minLength: 0)
                PLIcon(name: "chevrons-up-down", size: 14, color: PLColor.textSecondary)
            }
            .padding(.horizontal, 12).frame(minHeight: PLLayout.hitMin)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous).strokeBorder(PLColor.borderSubtle))
        }
        .accessibilityLabel("Key, \(draft.key)")
        .accessibilityIdentifier("editor-key")
    }

    @ViewBuilder private var history: some View {
        if let existing {
            let revisions = store.revisions(of: existing.id)
            if !revisions.isEmpty {
                PLListGroup(header: "Revision history", inset: false) {
                    ForEach(revisions) { revision in
                        HStack(spacing: PLSpace.s4) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(revision.date?.formatted(date: .abbreviated, time: .shortened) ?? "").plText(.body)
                                PLFont.sansText(Self.revisionLine(revision.song), .footnote, typeSize: typeSize).plText(.footnote, color: PLColor.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            PLButton(title: "Restore", variant: .secondary, size: .sm, icon: "rotate-ccw") {
                                send(.restore(SongEditorDraft(song: revision.song)))
                            }
                            .accessibilityLabel("Restore the version saved \(revision.date?.formatted(date: .abbreviated, time: .shortened) ?? "")")
                        }
                        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4).frame(minHeight: PLLayout.rowHeight)
                    }
                }
            }
        }
    }
}
