import ChordKit
import Domain
import SwiftUI
import UniformTypeIdentifiers

/// The song editor (PRD 6.1 B and J, wireframe screen 12): type or paste a chart with a live preview, fill the required credits,
/// and save; a saved song keeps its revision history on this device, each one restorable into the editor.
/// The chart box takes chords above the words, ChordPro in brackets or both, and reads every line the same way (`SongTextReading`).
struct SongEditorScreen: View {
    /// nil writes a new song; an id edits that song (never a starter hymn).
    var songID: String?
    /// A song not saved yet that the editor opens filled in with, such as one read off a picture; saving makes it a new song.
    var starting: Song?
    /// Text the editor opens with, as Paste in Add song hands it over: a new song whose chart box already holds it, read.
    var pasted: String?
    /// Where a new song goes: where Add to stood when the page was opened. nil for a saved song, which stays where it is, also
    /// when it was removed and is saved again as a new song (`Store.placeToSaveAgain`).
    var target: AddTarget?
    /// Where a new song goes once saved (its chart); an edited song goes back to where it was opened.
    var onSaved: (Song) -> Void = { _ in }
    /// Set when the editor is the picture check's, which has no Back: a Cancel in the bar asks about typed changes itself, then calls this.
    var cancelsWith: (() -> Void)?

    @Environment(Store.self) private var store
    @Environment(\.songEditorDemo) private var demo
    @Environment(LeaveGate.self) private var gate
    @Environment(\.dismiss) private var dismiss
    /// False at the root of the iPad Library's detail column, which has no Back: there the Library and sidebar taps ask instead.
    @Environment(\.isPresented) private var pushed
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft = SongEditorDraft()
    /// This sitting: its mode is fixed when the editor opens, and it says whether typed changes are unsaved (`SongEditorSession`).
    @State private var session = SongEditorSession(mode: .new, opening: SongEditorDraft())
    /// The song and its server version when the editor opened, so Save can tell that a teammate's newer one arrived since.
    @State private var opened: SongEditorOpening?
    @State private var cancelling = false
    @State private var seeded = false
    /// Where a new song goes, taken when the editor opened so a plus tap beside it cannot change it.
    @State private var startedFor: AddTarget = .mine
    @State private var width: CGFloat = 0
    @State private var detectingKey = false
    /// Read this page, over the web address the box holds alone (`PageLinkRead`).
    @State private var link = PageLinkRead()
    /// A tag typed but not added yet; Save adds it.
    @State private var typedTag = ""
    /// The tags the library's other songs have, read once when the editor opens rather than on every key typed.
    @State private var otherTags: [String] = []
    @FocusState private var typing: Bool
    /// A field took the keyboard: the bar's Back that asks is put up then, while the keyboard comes up, so the first key does not pay for it.
    @State private var tookKeys = false
    @State private var reveal = SongEditorChartReveal()
    /// What this sitting holds unsaved, for the question asked once the server ended the sign-in and this page is gone.
    @State private var held = HeldDraft()
    /// The chart text the last key already read (`chartText`), so the change it makes is not read a second time.
    @State private var typedText: String?

    /// Read by the id the song goes by now: the song's first save can be answered while the editor is open, and this is still that song.
    private var existing: Song? { songID.flatMap { store.song(store.currentSongID($0)) } }
    /// Whether a song that was removed under the editor has a library to be saved in again.
    private var canSaveAgain: Bool { opened.map { store.placeToSaveAgain($0.song, of: $0.group) != nil } ?? true }
    /// Two columns only when the screen is really wide: the iPad's detail column beside the Library is not.
    private var wide: Bool { sizeClass == .regular && width >= 700 }
    /// An editor that was pushed, once it has typed changes or a field has had the keyboard: its Back stands in for the system's.
    private var asksOnBack: Bool { (session.hasUnsavedWork || tookKeys) && cancelsWith == nil && pushed }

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
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { _ in tookKeys = true }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { _ in tookKeys = true }
        .plScreenBackground(takesTyping: true)
        .navigationTitle(songID == nil ? "New song" : "Song editor")
        .navigationBarTitleDisplayMode(.inline)
        // The way out is then the Back below, which asks first when something is typed (as Done does in Edit chart); hiding the system's also
        // stops swipe-back, which would drop the typing.
        .navigationBarBackButtonHidden(asksOnBack)
        .toolbar {
            if asksOnBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if session.hasUnsavedWork { gate.request { dismiss() } } else { dismiss() }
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
        .onAppear { [store] in gate.saveQuestion.follow(held) { $0.left(in: store) } }
        .onChange(of: typedTag) { held.tag = typedTag }
        // A key has told the sitting already, in the same write as the draft (`chartText`, `field`).
        .onChange(of: draft) { _, now in if now != session.draft { send(.changed(now)) } }
        .holdsUnsavedWork(.songEditor, session.hasUnsavedWork && cancelsWith == nil, in: gate)
        .alert("Discard your changes?", isPresented: Binding(get: { session.isAskingToRestore }, set: { if !$0 { send(.keepEditing) } })) {
            Button("Restore this version", role: .destructive) { send(.restoreConfirmed) }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Restoring replaces what you typed in this editor.")
        }
        .alert("This song was removed", isPresented: Binding(get: { session.isAskingToSaveAsNew }, set: { if !$0 { send(.keepEditing) } })) {
            if canSaveAgain { Button("Save as a new song") { send(.saveAsNewConfirmed) } }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text(verbatim: RemovedSongWords.message(canSave: canSaveAgain))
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
        otherTags = store.library.tags(in: .listed(besides: existing.map { [$0.id] } ?? []))
        if let existing {
            opened = store.editorOpening(existing)
            held.opened = opened
            draft = SongEditorDraft(song: existing)
        } else if let starting {
            draft = SongEditorDraft(song: starting)
        } else if let pasted {
            draft.paste(pasted)
        } else if demo == "pasted" {
            // Pictures: Amazing Grace as a chord sheet, with one line the app cannot read.
            draft.paste(
                "Verse 1\nG       G7         C         G\nAmazing grace, how sweet the sound\nG            Em          D\nThat saved a wretch like me\nG  C  D  repeat"
            )
            draft.title = "Amazing Grace"
            draft.writers = "John Newton"
            draft.copyright = "Public domain"
        } else if demo == "sample" {
            // Pictures and tests: PRD 7.5's Amazing Grace pasted, the copyright line filled.
            draft.paste(SongEditorDraft.sampleChordPro)
            draft.copyright = "Public domain"
        }
        // Pasted text is work not saved yet: the sitting opens on an empty draft, so leaving asks before it is lost.
        session = SongEditorSession(mode: songID.map { .edit(store.currentSongID($0)) } ?? .new, opening: pasted == nil ? draft : SongEditorDraft())
    }

    /// Every move of the sitting goes through the session; what it asks for is done here.
    private func send(_ event: SongEditorSession.Event) {
        for effect in session.handle(event) {
            switch effect {
            case .replaceDraft(let version): draft = version
            case .write(let asNew): write(asNew: asNew)
            }
        }
        held.draft = session.hasUnsavedWork ? session.draft : nil
    }

    /// Only the person's tap reads the page, and the song replaces the address only while the box still holds it (`SongEditorDraft.fill`).
    private func readPage() {
        typing = false
        let address = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        for effect in link.handle(.tap(text: draft.text)) {
            guard case .read(let url) = effect else { continue }
            Task {
                let result = await PageLinkReading.read(link: url)
                let filled = perform(link.handle(.finished(address: address, result)))
                announce(filled: filled, failed: { if case .failure = result { true } else { false } }())
            }
        }
    }

    /// Says only what the editor did: a late answer the moves dropped, because the box changed meanwhile, changes nothing and so says nothing.
    private func announce(filled: Bool, failed: Bool) {
        let words: String
        switch failed ? link.problem : nil {
        case .needsConnection?: words = String(localized: "This page did not load. Check your connection. The address stays in the box.")
        case .noChords?: words = String(localized: "No chords found on this page. The address stays in the box.")
        case nil:
            guard filled else { return }
            words = String(localized: "Page read. The title and chart are filled in.")
        }
        AccessibilityNotification.Announcement(words).post()
    }

    /// True when the song went into the box.
    private func perform(_ effects: [PageLinkRead.Effect]) -> Bool {
        var filled = false
        for effect in effects {
            if case .fill(let song, let address) = effect { filled = draft.fill(from: song, replacing: address) }
        }
        return filled
    }

    private func save() {
        typing = false
        if let opened {
            var whole = draft
            whole.addTag(typedTag)
            if store.saveHidden(whole, openedOn: opened) {
                send(.written)
                return dismiss()
            }
        }
        send(.save(songThere: existing != nil))
    }

    private func write(asNew: Bool) {
        draft.addTag(typedTag)
        typedTag = ""
        let target = asNew ? nil : existing
        let id = target?.id ?? store.newSongID(ccli: draft.ccli, title: draft.title)
        let song: Song
        if let opened, target == nil {
            guard let saved = store.saveAgain(draft, as: id, openedOn: opened) else { return }
            song = saved
        } else {
            song = draft.song(existing: target, id: id)
            // Set again here, since a plus tap beside the open editor changes the store's target.
            if asNew { store.addTarget = startedFor }
            if let opened { store.saveFromEditor(song, openedOn: opened) } else { store.saveEdited(song) }
        }
        send(.written)
        if asNew {
            onSaved(song)
            if songID != nil { dismiss() }
        } else {
            dismiss()
        }
    }

    // MARK: Pieces

    /// A new song's bar already says "New song"; the line above the chart names only a saved song.
    @ViewBuilder private var eyebrow: some View {
        if let existing {
            Text(verbatim: String(localized: "Editing · \(existing.title)")).plText(.overline, color: PLColor.accent)
        }
    }

    private var chartEditor: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text("Chart").plText(.footnote, color: PLColor.textSecondary)
            PLFlowLayout(alignment: .center, spacing: 6) {
                PasteButton(payloadType: String.self) { strings in
                    guard let pasted = strings.first else { return }
                    let hadChart = !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    draft.paste(pasted)
                    reveal.ask(caret: hadChart ? draft.text.utf16.count : nil)
                }
                .buttonBorderShape(.capsule).tint(PLColor.accent).labelStyle(.titleAndIcon)
                .accessibilityIdentifier("paste-chordpro")
                sectionChip("Verse") { reveal.ask(caret: draft.addSection("verse")) }
                sectionChip("Chorus") { reveal.ask(caret: draft.addSection("chorus")) }
                sectionChip("Bridge") { reveal.ask(caret: draft.addSection("bridge")) }
            }
            SongEditorChartField(text: chartText.timedKey("EditorChartKey"), shown: draft.text, typing: typing, focus: $typing, reveal: reveal)
                .equatable()
                .onChange(of: draft.text) { _, now in
                    guard now != typedText else { return }
                    typedText = nil
                    draft.textChanged()
                    link.handle(.boxChanged(now))
                }
            chartStatus
            Text("Chords go above the words they sit over, or in square brackets like [G]grace. Labels such as Verse 1 become sections.")
                .plText(.caption, color: PLColor.textSecondary)
            if !draft.reading.unreadable.isEmpty {
                PLCard {
                    VStack(alignment: .leading, spacing: PLSpace.s2) {
                        Text("\(draft.reading.unreadable.count) lines the app could not read as chords").plText(.footnote, color: PLColor.warning)
                        ForEach(Array(draft.reading.unreadable.enumerated()), id: \.offset) { _, line in
                            Text(line).font(PLText.mono.font).foregroundStyle(PLColor.textPrimary)
                        }
                    }
                }
                .accessibilityIdentifier("unreadable-lines")
            }
        }
    }

    /// A key in the chart changes the text, reads a typed directive and tells the sitting in one write, so the editor is drawn once for it.
    private var chartText: Binding<String> {
        Binding(
            get: { draft.text },
            set: { new in
                guard new != draft.text else { return }
                var next = draft
                next.text = new
                next.textChanged()
                typedText = new
                draft = next
                link.handle(.boxChanged(new))
                send(.changed(next))
            })
    }

    /// The same one write for a key in a credit field.
    private func field(_ path: WritableKeyPath<SongEditorDraft, String>) -> Binding<String> {
        Binding(
            get: { draft[keyPath: path] },
            set: { new in
                guard new != draft[keyPath: path] else { return }
                var next = draft
                next[keyPath: path] = new
                draft = next
                send(.changed(next))
            })
    }

    /// What the box holds, in a line: how many chords were read and in which notation, or why nothing will save.
    @ViewBuilder private var chartStatus: some View {
        switch draft.reading.kind {
        case .empty:
            EmptyView()
        case .webAddress:
            VStack(alignment: .leading, spacing: PLSpace.s2) {
                statusLine("This is a web address, not a chord sheet", icon: "circle-alert", warning: true)
                PLButton(
                    title: link.isReading ? "Reading the page" : "Read this page", variant: .tinted, size: .md, icon: "languages", full: true,
                    action: readPage
                )
                .disabled(link.isReading).accessibilityIdentifier("read-this-page")
                Text("Reads the page as the share panel does. Needs a connection; the address is sent only to that site.")
                    .plText(.caption, color: PLColor.textSecondary).padding(.horizontal, 4)
                switch link.problem {
                case .needsConnection:
                    statusLine("This page did not load. Check your connection. The address stays in the box.", icon: "circle-alert", warning: true)
                case .noChords:
                    statusLine("No chords found on this page. The address stays in the box.", icon: "circle-alert", warning: true)
                case nil:
                    EmptyView()
                }
            }
        case .wordsOnly:
            statusLine("No chords found yet. The words save as they are.", icon: "info", warning: false)
        case .chords(let count, let notation):
            switch notation {
            case .aboveWords: statusLine("\(count) chords read, written above the words", icon: "check", warning: false)
            case .brackets: statusLine("\(count) chords read, in ChordPro brackets", icon: "check", warning: false)
            case .mixed: statusLine("\(count) chords read, above the words and in brackets", icon: "check", warning: false)
            }
        }
    }

    private func statusLine(_ words: LocalizedStringKey, icon: String, warning: Bool) -> some View {
        HStack(spacing: PLSpace.s3) {
            PLIcon(name: icon, size: 16, color: warning ? PLColor.warning : PLColor.accentSoftText)
            Text(words).plText(.subhead, color: warning ? PLColor.warning : PLColor.accentSoftText)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PLSpace.s4).padding(.vertical, PLSpace.s3).frame(minHeight: PLLayout.hitMin)
        .background(warning ? PLColor.surfaceSunken : PLColor.accentSoft, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
        .accessibilityElement(children: .combine).accessibilityIdentifier("chart-status")
    }

    /// Beats per chord, entered once (`SongEditorBeatsCard`), for every line of the chart that has chords.
    @ViewBuilder private var beatsEditor: some View {
        if !draft.beatsLines.isEmpty {
            SongEditorBeatsCard(
                lines: draft.beatsLines,
                set: { section, line, chord, beats in draft.setBeats(section: section, line: line, chord: chord, to: beats) },
                clear: { section, line in draft.clearBeats(section: section, line: line) }
            )
            .equatable()
        }
    }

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
                    SongEditorPreviewChart(sections: draft.chart.sections, credits: previewCredits).equatable()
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
            PLTextField(label: "Title", placeholder: "Amazing Grace", text: field(\.title).timedKey("EditorFieldKey"), helper: required(draft.title))
            PLTextField(
                label: "Writers", placeholder: "John Newton", text: field(\.writers).timedKey("EditorFieldKey"),
                helper: required(draft.writers, draft.requiresWriters))
            PLTextField(
                label: "Copyright line", placeholder: "Public domain, or © and the publisher", text: field(\.copyright).timedKey("EditorFieldKey"),
                helper: required(draft.copyright, draft.requiresCopyright))
            if !store.words.isBand {
                PLTextField(
                    label: "CCLI song number", placeholder: "22025", text: field(\.ccli).timedKey("EditorFieldKey"),
                    helper: "Leave it empty for a public domain song.")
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
            .disabled(draft.chart.chords.isEmpty)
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
                SongEditorHistory(revisions: revisions, restore: { send(.restore(SongEditorDraft(song: $0))) }).equatable()
            }
        }
    }
}

extension EnvironmentValues {
    /// A test launch's fill for the editor (`editor=sample`, or `pasted` on Paste chords and lyrics), put here by `AppDependencies`.
    @Entry var songEditorDemo: String?
}
