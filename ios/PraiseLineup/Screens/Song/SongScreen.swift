import SwiftUI
import UIKit

enum SongSheet: Identifiable, Hashable {
    case key, capo, display, listen, sound, chord(String)
    /// Edit chart (PLS-112): a chord's menu, a word's menu, the chord picker, the word editor and the saved versions.
    case chordMenu(ChartChordTarget), pickChord(ChartChordPick), editWord(ChartWordTarget), versions
    /// A typed note on a line or a section's heading: its section and line (`LineNote.heading`).
    case note(section: Int, line: Int)
    var id: String {
        switch self {
        case .key: "key"; case .capo: "capo"; case .display: "display"; case .listen: "listen"; case .sound: "sound"; case .chord(let c): "chord-\(c)"
        case .chordMenu(let t): "chord-menu-\(t.anchor.id)"
        case .pickChord(let p): "pick-\(p.id)"
        case .editWord(let w): "edit-word-\(w.anchor.id)-\(w.offset)"
        case .versions: "versions"; case .note(let section, let line): "note-\(section)-\(line)"
        }
    }
    /// The sheets with a text field leave room for the keyboard.
    var takesTyping: Bool { if case .pickChord = self { true } else if case .editWord = self { true } else if case .note = self { true } else { false } }
}

/// The song chart (PRD 7.3): title, badges, the fitted chart, Mark ready (opened from This Sunday only), and the five-button dock with its sheets.
/// Drummers get the tempo panel instead of the dock; vocals start with lyrics only.
struct SongScreen: View {
    var focus: Binding<Bool>?
    /// Opened from This Sunday: the chart as the lineup says it is played, the drummer's Save for team sets this Sunday's tempo, and Mark ready
    /// shows under the chart. From the Library a song is not being practised for a Sunday, so it has no Mark ready.
    var inLineup = false

    @Environment(ChurchStore.self) var store
    @Environment(SyncEngine.self) private var sync
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    /// At the accessibility text sizes the chord sheet's drawing, key of fingers and instrument switch stack taller than an automatic sheet, so it opens full height and nothing is cut off.
    private var chordSheetNeedsRoom: Bool { if case .chord = openSheet, typeSize.isAccessibilitySize { true } else { false } }
    /// A chord sheet opens a little higher than an automatic sheet, for every instrument, so a guitar or ukulele drawing with its string names and key of fingers shows "Swipe for other fingerings" whole and switching instruments keeps the sheet still.
    private var chordSheetIsTall: Bool { if case .chord = openSheet { true } else { false } }
    @State private var currentID: String
    @Environment(RecordingSession.self) private var recording
    @State private var removing: Song?
    @Environment(\.dismiss) private var dismiss
    @Environment(LeaveGate.self) private var gate
    @State private var sheet: SongSheet?
    @State private var listenOpening: (mode: RecordingMode, changing: Bool) = (.recording, false) // Which pick Listen opens on (the strip's switch asks for the sing-along choice when the song has none yet), and whether it opens on the results with the saved pick kept aside (the strip's Change recording).
    /// The Draw button: with it on a finger draws on the chart as well as Apple Pencil, and Apple's tool picker shows.
    @State private var drawing = false
    /// The Clear drawing alert is up (PLS-461).
    @State private var clearingInk = false
    /// Edit chart (PLS-112): the draft while the chart is edited by tapping, nil while it is read.
    @State private var edit: ChartEditSession?
    /// Done, or Edit as text, with unsaved changes: Save, Discard changes or Keep editing.
    @State private var leaving: EditLeave?
    @State private var textEditorShown = false
    /// What the last Save kept, read beside Save until the next change.
    @State private var savedNote: String?
    @State var chartArea: CGSize = .zero
    @State var headerHeight: CGFloat = 0
    @State var layout = ChartLayout(size: 18, pages: [[[]]])
    @State private var largestSize = ChartFitter.largestSize
    @State var page = 0
    @State var scroll = ScrollPosition(edge: .top)
    @State var scrollY: CGFloat = 0
    /// Whether the chart moves by itself while the click plays (PLS-400).
    @State var follow = ChartFollow()
    @State private var appliedLaunchState = false
    /// Where each chord falls in time, read from the song's chart when it changes; nil for a song with no chord (nothing lights then).
    @State var timeline: ChordTimeline?
    /// The chord sounding now while the click plays: lit on the chart, which follows it.
    @State var lit: InkAnchor?
    /// While the click plays, its tempo bar (a drummer's full tempo panel) shows over the chart only until 3 s after the count-in or
    /// the last touch on it, so it does not take the song's room (PLS-31). Each touch counts up and starts the 3 s again.
    @State private var barShown = false
    @State private var barTouch = 0
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let metronome = MetronomeEngine.shared

    private enum EditLeave { case done, text }

    /// Height of the Mark ready row under the chart, kept out of the fitted area.
    private static let readyBlock: CGFloat = 76
    private static let pageDots: CGFloat = 30
    private static let minimumFitHeight: CGFloat = 240
    private static let barShowsFor: Duration = .seconds(3)

    init(songID: String, focus: Binding<Bool>? = nil, inLineup: Bool = false) {
        self.focus = focus
        self.inLineup = inLineup
        _currentID = State(initialValue: songID)
    }

    /// Read by the id the song goes by now: the chart can open just before the song's first save is answered, and the answer renames it.
    private var current: Song? {
        let id = store.currentSongID(currentID)
        return inLineup ? store.lineupSong(id) ?? store.song(id) : store.song(id)
    }

    var body: some View {
        if let song = current {
            content(song).removeSongDialog($removing, store: store) { dismiss() }
        } else {
            ContentUnavailableView("Song not found", systemImage: "music.note")
        }
    }

    // MARK: Derived state

    private struct FitInputs: Equatable {
        var songID: String, chordPro: String, key: String, capo: Int, lyricsOnly: Bool, showNotes: Bool, diagrams: Bool, nashville: Bool, fit: Bool, size: Int?, columns: Int
        var area: CGSize, headerHeight: CGFloat, smallest: Int, typeSize: DynamicTypeSize, wide: Bool
        var marks: [ChordMark], added: [AddedChord], editing: Bool, notes: [LineNote], ready: Bool
    }

    private var wide: Bool { sizeClass == .regular }
    private var margin: CGFloat { wide ? 32 : 20 }

    private func inputs(_ song: Song, _ prefs: SongPrefs) -> FitInputs {
        FitInputs(songID: song.id, chordPro: edit?.song.chordPro ?? song.chordPro, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes, diagrams: prefs.showDiagrams == true, nashville: numbers(prefs),
                  fit: prefs.fit, size: prefs.size, columns: prefs.columns, area: chartArea, headerHeight: headerHeight,
                  smallest: settings.smallestTextSize, typeSize: typeSize, wide: wide, marks: edit?.marks ?? store.shownMarks(for: song),
                  added: edit?.added ?? store.shownAddedChords(for: song), editing: edit != nil,
                  notes: edit == nil ? store.shownLineNotes(song.id) : [], ready: showsReady(song))
    }

    private func showsReady(_ song: Song) -> Bool { inLineup && edit == nil && store.isOnThisSunday(song.id) }

    /// Editing, the chords are what is edited, so they show whatever the person reads otherwise.
    func lyricsOnly(_ prefs: SongPrefs) -> Bool { edit == nil && (prefs.lyricsOnly ?? (settings.myPart != .chords)) }

    /// Spells the chords for the key this person plays in. Editing, the chart drawn is the team's song in its own key, whatever Sunday's lineup
    /// transposes it to, and the display still moves it to the person's key. The chart passes `nashville` to draw Nashville numbers when they are on.
    private func display(_ song: Song, _ prefs: SongPrefs, nashville: Bool = false) -> ChordDisplay {
        ChordDisplay(writtenKey: edit?.song.key ?? song.key, key: prefs.key ?? song.key, capo: prefs.capo, nashville: nashville)
    }

    /// Editing shows chord names, as marks and menus work on them; reading shows numbers when this song's Nashville numbers are on.
    private func numbers(_ prefs: SongPrefs) -> Bool { edit == nil && prefs.nashville == true }

    private func refit(_ song: Song, _ prefs: SongPrefs) {
        // The header's height arrives a frame after the area; fitting before it fitted a chart that is then fitted again.
        guard chartArea.width > 0, headerHeight > 0 else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs),
                                 showNotes: prefs.showNotes, credits: song.credits, traits: traits, beatsPerBar: song.beatsPerBar)
        let width = chartArea.width - margin * 2
        let height = chartArea.height - headerHeight - 12
        let smallest = CGFloat(settings.smallestTextSize)
        // Too little room to fit anything (the drummer's panel on an iPhone): scroll at the smallest size instead of paging.
        // Editing, the chart scrolls in one column at the person's size, like a document, so every chord stays in reach.
        let editing = edit != nil
        let fit = prefs.fit && height >= Self.minimumFitHeight && !editing
        let fixed = prefs.fit && !editing ? (fit ? nil : smallest) : CGFloat(prefs.size ?? (wide ? 20 : 18))
        let area = CGSize(width: width, height: max(height, 100))
        let new = fitter.layout(in: area, smallest: smallest, columns: editing ? 1 : prefs.columns, fit: fit, fixedSize: fixed, tail: showsReady(song) ? Self.readyBlock : 0,
                               pageInset: Self.pageDots, maxColumns: 3, linesStayWhole: true,
                               largest: UIDevice.current.userInterfaceIdiom == .phone ? ChartFitter.iphoneFitLimit : ChartFitter.largestSize)
        if new != layout { layout = new; page = min(page, max(new.pages.count - 1, 0)) }
        largestSize = fitter.largestWholeSize(from: ChartFitter.largestSize, smallest: smallest, columns: prefs.columns, in: area)
    }

    // MARK: Body

    @ViewBuilder private func content(_ song: Song) -> some View {
        let prefs = store.prefs(song.id)
        let part = settings.myPart
        let playing = clicking
        let floats = playing && !voiceOver
        let bpm = Binding<Int>(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) })
        // The team's song as saved: a change to it finds this person's marks their chords again (PLS-112).
        let master = store.song(song.id) ?? song
        // A GeometryReader's size is the room inside the safe area, whether the chart scrolls under the dock or is paged above it.
        GeometryReader { geo in
            VStack(spacing: 0) {
                if layout.isPaged { pagedChart(song, prefs) } else { scrollingChart(song, prefs) }
            }
            .onChange(of: geo.size, initial: true) { _, size in chartArea = size }
            // A tap on the chart holds the auto-scroll until the pill is pressed (PRD 6.3).
            .simultaneousGesture(TapGesture().onEnded { follow.send(.tapped) })
        }
        // The click's bar floats over the chart, so the chart keeps its fit and its text size while the bar comes and goes.
        .overlay(alignment: .bottom) {
            if part != .drums && floats && barShown {
                metronomeBar(song, prefs, bpm: bpm)
                    .simultaneousGesture(TapGesture().onEnded { barTouch += 1 })
                    .frame(maxWidth: wide ? 500 : .infinity)
                    .padding(.horizontal, wide ? 0 : 12)
                    .padding(.bottom, 8)
                    .transition(barTransition)
            }
        }
        .background(PLColor.surfaceCard)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if let edit {
                    editBar(song, edit)
                } else {
                ListenStrip(song: song, chartKey: prefs.key ?? song.key, onOpenListen: { listenOpening = ($0, $1); sheet = .listen }, onPlayInOriginal: {
                    if let original = song.originalKey { store.update(song.id) { $0.key = original == song.key ? nil : original } }
                })
                if part == .drums && floats {
                    // While the click plays the chart fits above the strip, and the full panel opens over the chart in the strip's place.
                    drumStrip(song, prefs)
                        .opacity(barShown ? 0 : 1).accessibilityHidden(barShown)
                        .overlay(alignment: .bottom) {
                            if barShown {
                                drumPanel(song, prefs, bpm: bpm)
                                    .simultaneousGesture(TapGesture().onEnded { barTouch += 1 })
                                    .fixedSize(horizontal: false, vertical: true)
                                    .transition(barTransition)
                            }
                        }
                } else if part == .drums {
                    drumPanel(song, prefs, bpm: bpm)
                } else {
                    if playing && !floats { metronomeBar(song, prefs, bpm: bpm) }
                    dock(song, prefs)
                }
                }
            }
            .frame(maxWidth: wide ? 500 : .infinity)
            .padding(.horizontal, wide ? 0 : 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
        }
        // Nothing here takes typing. On an iPad rotated after launch, UIKit can report a keyboard that is not there, which would lift the dock and shrink the chart.
        .ignoresSafeArea(.keyboard)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(edit == nil ? "" : "Edit chart")
        .navigationBarBackButtonHidden(edit != nil) // Editing, the way out is Done, which asks about unsaved changes.
        .holdsUnsavedWork(.chartEdit, edit?.hasChanges == true, in: gate)
        .toolbar {
            if let focus, edit == nil {
                ToolbarItem(placement: .topBarLeading) {
                    PLIconButton(icon: focus.wrappedValue ? "minimize-2" : "maximize-2", variant: .secondary, size: 34,
                                 label: focus.wrappedValue ? "Show setlist" : "Full screen chart") { withAnimation(PLMotion.easeOut) { focus.wrappedValue.toggle() } }
                }
                .sharedBackgroundVisibility(.hidden) // the design's plain circle, not a circle inside the bar's glass
            }
            // A song of my own can be given to a group I lead: the group gets its own copy (PRD L).
            if song.own == true, !store.groupsToAddTo.isEmpty, edit == nil, !drawing {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(store.groupsToAddTo) { group in
                            Button(group.church.name) { store.copyToGroup(song.id, group: group.id) }
                        }
                    } label: {
                        PLIcon(name: "users", size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                            .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel("Add to a group").accessibilityIdentifier("song-add-to-group")
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // A song shared under an open licence (CC BY 3.0) can always be taken out as text; the licence forbids locking it away.
            if edit == nil, !drawing, song.isOpenLicence {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: song.sharedText, subject: Text(song.title)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .medium)).foregroundStyle(PLColor.textPrimary)
                            .frame(width: 34, height: 34).background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel("Share chart as text").accessibilityIdentifier("song-share-text")
                }
                .sharedBackgroundVisibility(.hidden)
            }
            if edit == nil, !drawing, store.canRemove(song.id) {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(store.isUsed(song.id) ? "Archive song" : "Delete song", systemImage: "trash", role: .destructive) { removing = song }
                    } label: {
                        PLIcon(name: "ellipsis", size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                            .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel("More").accessibilityIdentifier("song-more")
                }
                .sharedBackgroundVisibility(.hidden)
            }
            if drawing, edit == nil {
                // Undo, Redo and Clear take back what was drawn; the other buttons wait until Done (PLS-461).
                let key = prefs.key ?? song.key, only = lyricsOnly(prefs)
                inkStepButton("undo-2", label: "Undo drawing", id: "song-ink-undo", enabled: store.canUndoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)) {
                    store.undoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                }
                inkStepButton("redo-2", label: "Redo drawing", id: "song-ink-redo", enabled: store.canRedoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)) {
                    store.redoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                }
                inkStepButton("trash", label: "Clear drawing", id: "song-ink-clear", enabled: store.hasInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)) {
                    clearingInk = true
                }
            }
            if edit == nil {
                // Draw: ink on the chart, kept on this device. Apple Pencil draws at once; this button lets a finger draw too.
                ToolbarItem(placement: .topBarTrailing) {
                    Button { drawing.toggle() } label: {
                        PLIcon(name: drawing ? "check" : "pen-tool", size: 17, color: drawing ? PLColor.textOnAccent : PLColor.textPrimary).frame(width: 34, height: 34)
                            .background(drawing ? PLColor.accentFill : PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel(drawing ? "Done drawing" : "Draw").accessibilityIdentifier("song-draw")
                }
                .sharedBackgroundVisibility(.hidden)
                if !drawing {
                // Listen: the song in Spotify, for everyone (PLS-64).
                ToolbarItem(placement: .topBarTrailing) {
                    Button { listenOpening = (.recording, false); sheet = .listen } label: {
                        PLIcon(name: "headphones", size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                            .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel("Listen").accessibilityIdentifier("song-listen")
                }
                .sharedBackgroundVisibility(.hidden)
                // Edit chart (PLS-112): everyone marks chords on their own chart by tapping; a leader also changes the team's chart here, or
                // in the text editor one tap further.
                ToolbarItem(placement: .topBarTrailing) {
                    Button { startEditing(song) } label: {
                        PLIcon(name: "pencil", size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                            .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel("Edit chart").accessibilityIdentifier("song-edit")
                }
                .sharedBackgroundVisibility(.hidden)
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    PLButton(title: "Done", size: .sm) { leave(.done) }.fixedSize().accessibilityIdentifier("edit-done")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        // A sheet that takes typing is full height, so it stands still when the keyboard comes up under its field.
        .plSheet(item: shownSheet, detent: openSheet == .key || openSheet == .sound ? .medium : openSheet == .listen || openSheet == .versions || openSheet == .display || openSheet?.takesTyping == true || chordSheetNeedsRoom ? .large : chordSheetIsTall ? .tall : .auto,
                 takesTyping: openSheet?.takesTyping == true) { item in sheetView(item, song: song, prefs: prefs) }
        // An alert, not a dialog: a dialog opens as a popover over the chart and leaves out Keep editing.
        .alert("Save your changes?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } })) {
            Button("Save") { save(song); finishLeaving() }
            Button("Discard changes", role: .destructive) { finishLeaving() }
            Button("Keep editing", role: .cancel) { leaving = nil }
        } message: {
            let msg = edit?.songChanged == true ? String(localized: "You changed everyone's chart and have not saved.") : String(localized: "You changed the chart and have not saved.")
            Text(msg)
        }
        // An alert, so Cancel and the destructive choice sit where the others do; Undo brings the drawing back until the person leaves the song.
        .alert("Clear your drawing?", isPresented: $clearingInk) {
            Button("Cancel", role: .cancel) {}
            Button("Clear drawing", role: .destructive) {
                store.clearInk(for: song.id, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs))
            }
        } message: { Text(clearMessage(song, prefs)) }
        // Edit as text: today's editor, over the chart, for pasting a whole song or adding sections.
        .navigationDestination(isPresented: $textEditorShown) { SongEditorScreen(songID: song.id) }
        .onChange(of: inputs(song, prefs), initial: true) { _, _ in refit(song, prefs) }
        // A recording belongs to the song on screen: Prev, Next or leaving the page stops it. The session decides.
        .onChange(of: currentID) { _, id in page = 0; scroll.scrollTo(edge: .top); follow.send(.reset); recording.handle(.shown(songID: store.currentSongID(id))); restartClickIfPlaying(song, prefs) }
        // The team changed the chart: each mark finds its chord again, or goes with one line of notice.
        .onChange(of: master.chordPro, initial: true) { _, _ in store.reconcileMarks(song.id, name: display(song, prefs).name(for:)) }
        .onAppear { recording.handle(.shown(songID: store.currentSongID(currentID))); applyLaunchState(song, prefs); store.noteSongOpened(inLineup: inLineup) }
        .onDisappear { if !textEditorShown { recording.handle(.shown(songID: nil)) }; drawing = false; store.endInkSteps(); metronome.stop(for: clickOwner); store.clearMarkNotice(song.id) }
        .task(id: barTouch) { await hideBarLater() }
        .onChange(of: song.chordPro + "\(song.beatsPerBar)", initial: true) { _, _ in
            timeline = ChordTimeline(sections: song.chart.sections.anchoredToChart, beatsPerBar: song.beatsPerBar)
            lit = nil
            follow.send(.song(hasTimeline: timeline != nil, drums: part == .drums))
        }
        .onChange(of: part) { _, new in follow.send(.song(hasTimeline: timeline != nil, drums: new == .drums)) }
        .onChange(of: bandSource(song, prefs)) { _, _ in bandFollowsChart(song, prefs, drummer: settings.myPart == .drums) }
        .onChange(of: prefs.autoScroll, initial: true) { _, on in follow.send(.pill(on)) }
        .onChange(of: playing, initial: true) { _, on in follow.send(.click(on)) }
        .onChange(of: drawing) { _, on in follow.send(.drawing(on)) }
        // While the click plays the chord sounding is lit and the chart follows it, from the audio clock, not a timer of the screen's own.
        .task(id: playing ? timeline : nil) { await followClick() }
        .onChange(of: lit) { _, new in followChordPage(new) }
        .onChange(of: voiceOver) { _, on in
            if on { barShown = true }
            barTouch += 1
        }
        .background {
            // A song with chord beats follows its chords instead (`followChord`), so the time-based scroll leaves it alone.
            if playing && prefs.autoScroll && part != .drums && timeline == nil {
                TimelineView(.periodic(from: .now, by: 1 / 30)) { ctx in
                    Color.clear.onChange(of: ctx.date) { _, date in autoScrollTick(date, song: song, prefs: prefs) }
                }
            }
        }
    }

    // MARK: Chart

    /// The song's title and details, and the badges that change how it is played. Where the width allows, all on one row, so the chart
    /// gets the height; on a narrow screen the details and the badges go under the title.
    private func header(_ song: Song, _ prefs: SongPrefs) -> some View {
        let key = prefs.key ?? song.key
        let notTeam = key != song.key
        let lyricsOnly = lyricsOnly(prefs)
        // Ink drawn in another key (or capo) is hidden here, so a badge takes the person back to it in one tap.
        let other = inkShown(prefs) ? store.otherInk(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly) : nil
        // A drawing the leader shared with the team says so; a teammate's shared drawing names who drew it (PLS-110).
        let mine = store.ink(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly)
        let sharedMine = inkShown(prefs) && mine?.shared == true && mine?.groups.isEmpty == false
        let theirs = inkShown(prefs) ? store.sharedInk(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly) : []
        let hasBadges = prefs.capo > 0 || notTeam || lyricsOnly || other != nil || sharedMine || !theirs.isEmpty
        @ViewBuilder func badges() -> some View {
            if notTeam {
                Button { store.update(song.id) { $0.key = nil } } label: {
                    PLBadge(text: String(localized: "\(store.words.notGroupKey) · back to \(song.key)"), tone: .warning, icon: "undo-2")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel("\(store.words.notGroupKey). Back to \(song.key)")
            }
            if let other {
                // The same key with another capo is the one other way a drawing can be out of view here.
                let drawn: (badge: String, spoken: String) = other.key != key
                    ? (String(localized: "Drawn in \(other.key) · back to \(other.key)"), String(localized: "Drawn in \(other.key). Back to \(other.key)."))
                    : other.capo > 0
                    ? (String(localized: "Drawn at capo \(other.capo) · back to capo \(other.capo)"), String(localized: "Drawn at capo \(other.capo). Back to capo \(other.capo)."))
                    : (String(localized: "Drawn without capo · back to no capo"), String(localized: "Drawn without capo. Back to no capo."))
                Button { store.update(song.id) { $0.key = other.key == song.key ? nil : other.key; $0.capo = other.capo } } label: {
                    PLBadge(text: drawn.badge, tone: .accent, icon: "pen-tool")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel(drawn.spoken).accessibilityIdentifier("song-ink-badge")
            }
            if sharedMine { PLBadge(text: store.words.isBand ? String(localized: "Shared with the band") : String(localized: "Shared with the team"), tone: .accent, icon: "users").accessibilityIdentifier("song-ink-shared-badge") }
            ForEach(theirs, id: \.noteID) { layer in
                PLBadge(text: String(localized: "\(layer.authorFirstName)'s drawing"), tone: .accent, icon: "pen-tool").accessibilityIdentifier("song-ink-teammate-badge")
            }
            if prefs.capo > 0 { PLBadge(text: capoDescription(key: key, capo: prefs.capo), tone: .accent) }
            if lyricsOnly { PLBadge(text: "Lyrics only") }
        }
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 14) {
                    // ViewThatFits picks this row only when the title and byline fit on one line, so they need no line limit; with one, the
                    // audit's text-clipped check read them as cut beside This Sunday and the Schedule on the iPad, though the stack below takes over.
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(song.title).plText(.displayS).accessibilityAddTraits(.isHeader)
                        Text(song.subtitle).plText(.subhead, color: PLColor.textSecondary)
                    }
                    Spacer(minLength: 8)
                    if hasBadges { HStack(spacing: 6) { badges() } }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.title).plText(.displayM).accessibilityAddTraits(.isHeader)
                    Text(song.subtitle).plText(.subhead, color: PLColor.textSecondary).padding(.top, 2).padding(.bottom, 6)
                    if hasBadges { PLFlowLayout(alignment: .center, spacing: 6) { badges() }.padding(.bottom, 6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if prefs.showDiagrams == true, edit == nil, !lyricsOnly {
                let shown = sections(song), names = ChordDiagramStrip.names(in: shown, display: display(song, prefs))
                if !names.isEmpty { ChordDiagramStrip(names: names, sound: CapoSound(song, prefs, shown)) { sheet = .chord($0) }.padding(.bottom, 6) }
            }
            if let edit {
                VStack(alignment: .leading, spacing: 8) {
                    if canEditTeam(edit.song) {
                        PLSegmentedControl(ChartEditSession.Scope.allCases.map(\.rawValue),
                                           selection: Binding(get: { edit.scope.rawValue }, set: { v in
                                               let scope = ChartEditSession.Scope(rawValue: v) ?? .me
                                               withEdit { $0.setSide(scope) }
                                               if let side = self.edit?.scope { settings.lastEditScope = side }
                                           }))
                            .accessibilityIdentifier("edit-scope")
                    }
                    Text(editHint(edit)).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("edit-hint")
                    ChartBehindBanner(edit: edit, store: store)
                }
                .padding(.top, 6).padding(.bottom, 4)
            } else if let notice = prefs.markNotice {
                // The team changed a chord this person had marked: said once, here, until dismissed or the page is left.
                PLBanner(tone: .info, icon: "info", message: notice, onClose: { store.clearMarkNotice(song.id) })
                    .padding(.vertical, 6).accessibilityIdentifier("mark-notice")
            }
            if settings.myPart == .drums, let note = song.stageNote {
                Text(note).font(PLFont.sans(500, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.note)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PLColor.noteBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.vertical, 8)
            }
            Color.clear.frame(height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
    }

    /// The Show notes switch hides drawings with the typed notes; Draw brings them up to draw on.
    private func inkShown(_ prefs: SongPrefs) -> Bool { prefs.showNotes || drawing }

    /// The chart as this person sees it: the song with their marks on it (PLS-112), and a later section that repeats an earlier one in full
    /// drawn once and then reading "Chorus again", as in stage mode. Editing, the draft of the team's song with the draft marks, a hidden
    /// chord standing as a ghost, and every repeat written out so each chord is in reach.
    private func sections(_ song: Song) -> [ChartSectionModel] {
        if let edit { return AddedChords.apply(edit.added, to: ChordMarks.apply(edit.marks, to: edit.sections, editing: true)).anchoredToChart(collapsing: false) }
        // The typed notes go on after repeats are folded, so a note on one verse does not unfold the repeats of it.
        return store.withLineNotes(AddedChords.apply(store.shownAddedChords(for: song), to: ChordMarks.apply(store.shownMarks(for: song), to: song.chart.sections, editing: false)).anchoredToChart, for: song)
    }

    private func chart(_ song: Song, _ prefs: SongPrefs, columns: [[ChartSectionModel]], credits: Bool) -> some View {
        let editing = edit.map { e in
            ChartEditing(selected: e.selected, moving: e.moving?.anchor, onChord: { chordTapped($0) }, onWord: { wordTapped($0) })
        }
        return PLChordChart(sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes,
                            size: layout.size, columns: columns.count, columnsContent: columns, credits: credits ? song.credits : [],
                            footer: credits && showsReady(song) ? AnyView(readyRow(song)) : nil,
                            onChordTap: edit == nil ? { sheet = .chord($0) } : nil,
                            onNoteTap: edit == nil && prefs.showNotes && !drawing ? { sheet = .note(section: $0, line: $1) } : nil, beatsPerBar: song.beatsPerBar, reportsInkFrames: true, editing: editing,
                            lit: edit == nil ? lit : nil)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func readyRow(_ song: Song) -> some View {
        HStack {
            Spacer()
            PLReadyCheck(ready: Binding(get: { store.isReady(song.id) }, set: { store.setReady($0, for: song.id) }), large: true)
            Spacer()
        }
        .padding(.top, 20)
    }

    private func scrollingChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(song, prefs)
                chart(song, prefs, columns: layout.pages.first ?? [[]], credits: true)
            }
            .padding(.horizontal, margin).padding(.top, 4).padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .inkLayer(songID: song.id, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size, draws: drawing, editable: edit == nil, shown: inkShown(prefs))
            .overlayPreferenceValue(InkFramesKey.self) { frames in
                ChordFollower(frames: frames, target: lit) { followChord(at: $0) }
            }
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in scrollY = y }
        .onScrollPhaseChange { _, new in follow.send(.touching(new == .interacting || new == .decelerating || new == .tracking)) }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func pagedChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            // The header takes the height it needs, so a tall one at the largest text sizes does not cut its title to one line (PREB-49). When too little is left to page the chart, refit scrolls it.
            header(song, prefs).fixedSize(horizontal: false, vertical: true).padding(.horizontal, margin).padding(.top, 4)
            TabView(selection: Binding(get: { page }, set: { new in if new != page { follow.send(.swiped) }; page = new })) {
                ForEach(Array(layout.pages.enumerated()), id: \.offset) { i, columns in
                    VStack(alignment: .leading, spacing: 0) {
                        chart(song, prefs, columns: columns, credits: i == layout.pages.count - 1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, margin)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .inkLayer(songID: song.id, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size, draws: drawing && i == page, shown: inkShown(prefs))
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .accessibilityLabel("Chart page \(page + 1) of \(layout.pages.count)")
        }
    }

    // MARK: Dock and click

    private func dock(_ song: Song, _ prefs: SongPrefs) -> some View {
        let part = settings.myPart
        let key = prefs.key ?? song.key
        let lyricsOnly = lyricsOnly(prefs)
        return PLFitRow(whenTooWide: .shrink) {
            DockButton(label: "Key", value: key) { sheet = .key }
            if part == .chords { DockButton(label: "Capo", value: prefs.capo > 0 ? "\(prefs.capo)" : "–") { sheet = .capo } }
            if clicking {
                // The tempo you hear and the beat, with beat 1 in gold. With the bar hidden a tap brings it back; with it shown a tap stops the click.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
                    DockButton(label: "Click", value: "\(metronome.bpm)", active: true, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup,
                               beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1) {
                        if barShown { toggleClick(song, prefs) } else { showBar() }
                    }
                }
            } else {
                DockButton(label: "Click", icon: "metronome") { toggleClick(song, prefs) }
            }
            if part == .chords {
                DockButton(label: "Lyrics", icon: "mic-vocal", active: lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
            } else {
                DockButton(label: "Chords", icon: "music-2", active: !lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
            }
            DockButton(label: "Display", icon: "type") { sheet = .display }
        }
        .padding(5)
        .plGlass(in: Capsule())
        .accessibilityIdentifier("song-dock")
    }

    private func metronomeBar(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PLMetronomeBar(bpm: bpm, teamBpm: song.bpm, time: song.time, playing: clicking, beat: position?.beatInBar ?? -1,
                           countIn: position?.isCountIn == true, autoScroll: follow.pillShows(prefs.autoScroll),
                           onToggle: { toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                           onAutoScroll: { if follow.tapped { follow.send(.resume) } else { store.update(song.id) { $0.autoScroll.toggle() } } },
                           onSound: { sheet = .sound })
        }
    }

    private func drumPanel(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>) -> some View {
        let songs = inLineup ? store.lineup : store.songs
        let index = songs.firstIndex { $0.id == song.id } ?? 0
        let next = index + 1 < songs.count ? songs[index + 1] : nil
        let lyricsOnly = lyricsOnly(prefs)
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Spacer()
                PLIconButton(icon: "music-2", variant: .secondary, size: 34, label: "Show chords", active: !lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
                PLIconButton(icon: "audio-lines", variant: .secondary, size: 34, label: "Sound") { sheet = .sound } // A drummer has no tempo bar.
                PLIconButton(icon: "type", variant: .secondary, size: 34, label: "Display") { sheet = .display }
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
                let position = metronome.beatPosition(at: ctx.date)
                PLTempoPanel(feel: song.feel, bpm: bpm, teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                             playing: clicking, beat: position?.beatInBar ?? -1,
                             nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" },
                             onToggle: { toggleClick(song, prefs) }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                             onPrev: index > 0 ? { currentID = songs[index - 1].id } : nil,
                             onNext: next.map { n in { currentID = n.id } },
                             onSaveTeam: saveTeam(song, bpm: bpm, from: inLineup ? .thisSunday : .library))
            }
        }
    }

    /// Save for team, offered only where `tempoTarget` says so: This Sunday's date tempo, or the Library song's own tempo.
    private func saveTeam(_ song: Song, bpm: Binding<Int>, from place: TempoPlace) -> (() -> Void)? {
        store.tempoTarget(for: song.id, from: place).isOffered ? { store.saveTeamTempo(bpm.wrappedValue, for: song.id, from: place) } : nil
    }

    private func drumStrip(_ song: Song, _ prefs: SongPrefs) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
            DrumStrip(bpm: metronome.bpm, teamBpm: song.bpm, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup, beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1,
                      onOpen: showBar, onStop: { toggleClick(song, prefs) })
        }
    }

    /// One tap starts the click at the song's tempo, or this person's practice tempo if they set one.
    private func toggleClick(_ song: Song, _ prefs: SongPrefs) {
        if clicking {
            metronome.stop()
            barShown = false
        } else {
            metronome.start(owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars, band: bandArranger(song, prefs, drummer: settings.myPart == .drums))
            // The bar shows where it is, without moving in, so a drummer's panel stays under the finger that started the click.
            barShown = true; barTouch += 1
        }
    }

    /// Next or Previous while this page's click plays: the click follows the new song's tempo and time with no count-in, as stage mode does,
    /// so the panel, the strip and the chord lights all read the song on screen.
    private func restartClickIfPlaying(_ song: Song, _ prefs: SongPrefs) {
        guard clicking else { return }
        metronome.stop()
        metronome.start(owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: 0, band: bandArranger(song, prefs, drummer: settings.myPart == .drums))
    }

    private func showBar() {
        withAnimation(PLMotion.easeOut) { barShown = true }
        barTouch += 1
    }

    /// Hides the bar 3 s after the count-in ends and after the last touch on it. With VoiceOver on it stays, so every control stays in reach.
    private func hideBarLater() async {
        guard barShown, !voiceOver else { return }
        do {
            while clicking, metronome.beatPosition()?.isCountIn != false { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: Self.barShowsFor)
        } catch { return }
        guard !voiceOver else { return }
        withAnimation(PLMotion.easeOut) { barShown = false }
    }

    /// The bar slides down out of the way, or fades where the person asked for less motion.
    private var barTransition: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    /// A practice tempo is personal: the team tempo stays as the leader saved it (PRD 6.1 C).
    private func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.bpm = clamped }
    }

    // MARK: Launch state (screenshots and tests)

    private func applyLaunchState(_ song: Song, _ prefs: SongPrefs) {
        guard !appliedLaunchState, LaunchRoute.current.songID == song.id else { return }
        appliedLaunchState = true
        let state = LaunchState.current
        if state.flag("playing") == true { toggleClick(song, prefs) }
        if state.flag("focus") == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focus?.wrappedValue = true } }
        if let p = state.int("page") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { page = p } }
        // `edit=me` or `edit=all` opens Edit chart in that scope, for tests and pictures.
        if let scope = state["edit"] { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { startEditing(song, scope: scope == "all" ? .all : .me) } }
        if let s = state["sheet"] {
            let parts = s.split(separator: ":", maxSplits: 1).map(String.init)
            let item: SongSheet? = switch parts[0] {
            case "key": .key
            case "capo": .capo
            case "display": .display
            case "sound": .sound
            case "chord": parts.count > 1 ? .chord(parts[1]) : nil
            default: nil
            }
            if let item { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sheet = item } }
        }
    }

    // MARK: Sheets

    /// The typed note at a place: the person's own, and what the leader shared there. A leader opening the song from a date can share it.
    private func lineNoteSheet(_ song: Song, section: Int, line: Int, close: @escaping () -> Void) -> some View {
        let sections = song.chart.sections
        let place = line == LineNote.heading ? (sections.indices.contains(section) ? sections[section].label : nil) ?? String(localized: "this section") : String(localized: "this line")
        let notes = store.lineNotes(song.id, section: section, line: line)
        let mine = notes.first
        let shareID = inLineup && store.isLeader ? store.thisSundayLineupSongID(song.id) : nil
        let here = LineNotes.resolved(store.sharedLineNotes(song.id), lineCounts: sections.map(\.lines.count)).filter { $0.sits(at: section, line) }
        return LineNoteSheet(place: place, existing: notes.map(\.text).joined(separator: "\n"), shared: here, wasShared: mine?.shared == true,
                             shareTitle: shareID == nil ? nil : (store.words.isBand ? String(localized: "Share with the band") : String(localized: "Share with the team")),
                             onSave: { text, share in
                                 store.setLineNote(text, for: song.id, section: section, line: line)
                                 if let shareID, share != (mine?.shared == true) { store.setLineNoteShared(share, for: song.id, section: section, line: line, lineupSongID: shareID) }
                                 close()
                             },
                             onDelete: { store.removeLineNote(for: song.id, section: section, line: line); close() }, onClose: close)
    }

    @ViewBuilder private func sheetView(_ item: SongSheet, song: Song, prefs: SongPrefs) -> some View {
        let close = { sheet = nil; withEdit { $0.send(.close) } }
        switch item {
        case .key:
            KeySheet(song: song, key: Binding(get: { store.prefs(song.id).key ?? song.key }, set: { k in store.update(song.id) { $0.key = k == song.key ? nil : k } }),
                     onTeamKey: inLineup && store.isLeader ? { k in store.setLineupKey(k, for: song.id) } : nil,
                     libraryKey: store.song(song.id)?.key,
                     onClose: close)
        case .capo:
            CapoSheet(key: prefs.key ?? song.key, capo: Binding(get: { store.prefs(song.id).capo }, set: { c in store.update(song.id) { $0.capo = c } }), onClose: close)
        case .display:
            // A leader opening a song from This Sunday can share this view's drawing on its lineup song, once the lineup is on the server.
            DisplaySheet(songID: song.id, key: prefs.key ?? song.key, size: Int(layout.size), largest: Int(largestSize), lyricsOnly: lyricsOnly(prefs),
                         shareLineupSongID: inLineup && store.isLeader ? store.thisSundayLineupSongID(song.id) : nil, onClose: close)
        case .listen:
            ListenSheet(song: song, chartKey: prefs.key ?? song.key, singerKeys: song.singerKeys.map(\.key), initialMode: listenOpening.mode, startsChanging: listenOpening.changing, onClose: close)
        case .sound:
            soundSheet(song, prefs, drummer: settings.myPart == .drums, onClose: { close(); barTouch += 1 })
        case .chord(let name):
            ChordSheet(name: name, sound: CapoSound(song, prefs, sections(song)), onClose: close)
        case .chordMenu(let target):
            let spell = display(song, prefs)
            ChordMenuSheet(target: target, shown: spell.name(for: target.chord), teamShown: spell.name(for: target.teamChord), word: wordUnder(target, song), scope: edit?.scope ?? .me,
                           onHide: { withEdit { $0.setMark(.hide, on: target) }; close() },
                           onStrike: { withEdit { $0.setMark(.strike, on: target) }; close() },
                           onPlayAnother: { switchSheet(to: .picking(.playAnother(target))) },
                           onBack: { withEdit { $0.setMark(nil, on: target) }; close() },
                           onChange: { switchSheet(to: .picking(target.mark == .added ? .changeAdded(target) : .change(target))) },
                           onMove: { withEdit { $0.send(.startMove(target)) }; close() },
                           onRemove: { withEdit { $0.removeChord(target) }; close() },
                           onRemoveAdded: { withEdit { $0.removePersonalChord(target) }; close() },
                           onClose: close)
        case .pickChord(let pick):
            let spell = display(song, prefs)
            let shown = pick.current.map(spell.name(for:))
            let pickScope: ChartEditSession.Scope = if case .add(let word) = pick, !(edit?.allows(.addChord, word: word) ?? false) { .me } else { edit?.scope ?? .me }
            ChordPickerSheet(pick: pick, shown: shown, suggestions: ChartEditSession.suggestions(for: shown, songChords: (edit?.song ?? song).chart.chords.map(spell.name(for:))),
                             scope: pickScope, onPick: { picked($0, for: pick, spell: spell); close() },
                             onEditWord: pick.word.flatMap { word in (edit?.allows(.editWord, word: word) ?? false) ? { switchSheet(to: .word(word)) } : nil }, onClose: close)
        case .editWord(let word):
            WordEditSheet(word: word, onSave: { text in withEdit { $0.editWord(word, to: text) }; close() }, onClose: close)
        case .note(let section, let line):
            lineNoteSheet(song, section: section, line: line, close: close)
        case .versions:
            VersionsSheet(deviceVersions: store.revisions(of: song.id), loadServer: { await sync.serverRevisions(of: song.id) }, onRestore: { version in withEdit { $0.restore(version.song) }; close() }, onClose: close)
        }
    }

    // MARK: Edit chart (PLS-112)
    /// A leader changes everyone's chart, and anyone their own song's; the starter songs stay as charted, marks aside.
    private func canEditTeam(_ song: Song) -> Bool { song.own == true ? !song.starter && !store.isParkedSong(song.id) : store.mayChangeGroupSong(song) }

    private func startEditing(_ song: Song, scope: ChartEditSession.Scope? = nil) {
        guard let master = store.song(song.id) else { return }
        drawing = false
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.stop(); barShown = false }
        savedNote = nil
        // Edit chart opens on the side this person used last on this device; a person who cannot change the team's chart is on their own.
        edit = ChartEditSession(song: master, marks: store.marks(master.id), added: store.addedChords(master.id),
                                scope: scope ?? settings.lastEditScope, mayChangeTeam: canEditTeam(master),
                                base: store.state.sync?.songVersions[master.id])
    }

    /// Changes the draft; a change after a save takes the save's note off the bar.
    private func withEdit(_ body: (inout ChartEditSession) -> Void) {
        guard var e = edit else { return }
        body(&e)
        if e.hasChanges { savedNote = nil }
        edit = e
    }

    private func leave(_ how: EditLeave) {
        guard let edit else { return }
        if edit.hasChanges { leaving = how } else { leaving = how; finishLeaving() }
    }

    private func finishLeaving() {
        let how = leaving
        edit = nil; leaving = nil
        if how == .text { textEditorShown = true }
    }

    /// Just for me keeps the marks with this person's song settings; For everyone saves the team's song as the text editor does, as a new
    /// version, and the drawings on an edited line follow their words.
    private func save(_ song: Song) {
        guard var e = edit else { return }
        switch store.saveChart(&e) {
        case .saved(let number): // A song on the server gets its version number there, which this device's count does not match.
            savedNote = ChurchState.isServerID(e.song.id) ? String(localized: "Saved") : String(localized: "Saved as version \(number)")
        case .savedMarks: savedNote = String(localized: "Saved your marks")
        case .asked: // The team's chart changed while this was open: the question of whose to keep is up, so the editor closes on it.
            edit = nil; leaving = nil; return
        case .nothing: break
        }
        edit = e
    }

    private func editHint(_ edit: ChartEditSession) -> String {
        if edit.moving != nil { return String(localized: "Tap the word to move the chord to.") }
        switch edit.scope {
        case .me: return String(localized: "Tap a word to add a chord, or a chord to hide it, strike it or play another one. Only your chart changes.")
        case .all: return String(localized: "Tap a chord to change, move or remove it. Tap a word to add a chord or fix it. Everyone sees it.")
        }
    }

    private func editStatus(_ edit: ChartEditSession) -> String {
        if edit.hasChanges {
            return edit.songChanged ? String(localized: "\(edit.changeCount) changes for everyone") : String(localized: "\(edit.changeCount) changes")
        }
        return savedNote ?? String(localized: "No changes")
    }

    /// Tapped a chord: while one is on the move it goes here; otherwise the chord's menu opens.
    private func chordTapped(_ target: ChartChordTarget) {
        guard let e = edit else { return }
        guard edit != nil else { return }
        withEdit { $0.send(.tapChord(target)) }
    }

    /// Tapped a word: a chord on the move goes here; otherwise the chord picker opens at once, with Edit the word inside it.
    private func wordTapped(_ word: ChartWordTarget) {
        guard edit != nil else { return }
        withEdit { $0.send(.tapWord(word)) }
    }

    /// A chord picked as the chart spells it, written back in the song's own key.
    private func picked(_ shown: String, for pick: ChartChordPick, spell: ChordDisplay) {
        let written = ChordPro.transposed(chord: shown, by: spell.transposition.inverse)
        withEdit { e in
            switch pick {
            case .playAnother(let target): e.setMark(.play(written), on: target)
            case .change(let target): e.changeChord(target, to: written)
            case .add(let word):
                if e.allows(.addChord, word: word) {
                    e.addChord(written, at: word)
                } else if e.scope == .me, let team = word.chord, word.mark != .added {
                    // A word under the team's chord: on their own chart they play another chord there.
                    e.setMark(.play(written), on: ChartChordTarget(anchor: word.anchor, chord: team, mark: word.mark, offset: word.offset))
                } else {
                    e.addPersonalChord(written, at: word)
                }
            case .changeAdded(let target): e.addPersonalChord(written, at: ChartWordTarget(anchor: target.anchor, offset: target.offset, text: ""))
            }
        }
    }

    /// The first word under a chord, for its menu's title.
    private func wordUnder(_ target: ChartChordTarget, _ song: Song) -> String {
        let words = ChordMarks.segment(at: target.anchor, in: edit?.sections ?? song.chart.sections).map(ChordMarks.word(of:)) ?? ""
        return words.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? words
    }

    /// One sheet closes before the next opens, so the second is not drawn into the first.
    /// The session holds the place it is going to, and shows it only if nothing else happened meanwhile, so Done or another tap in that
    /// moment cannot open a picker over the reading chart.
    private func switchSheet(to focus: ChartEditSession.Focus) {
        sheet = nil
        withEdit { $0.send(.switchTo(focus)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withEdit { $0.send(.arrive) } }
    }

    /// The edit sheet the session's focus calls for, if any.
    private var editSheet: SongSheet? {
        switch edit?.focus {
        case .menu(let target): .chordMenu(target)
        case .picking(let pick): .pickChord(pick)
        case .word(let word): .editWord(word)
        case .versions: .versions
        default: nil
        }
    }

    private var openSheet: SongSheet? { editSheet ?? sheet }

    private var shownSheet: Binding<SongSheet?> {
        Binding(get: { openSheet }, set: { new in
            if new == nil, editSheet != nil { withEdit { $0.send(.close) } }
            sheet = new
        })
    }

    /// The bar under the chart while editing: Undo, Redo and Revert, what stands unsaved, and Save; editing for everyone, Versions and Edit as text above them.
    private func editBar(_ song: Song, _ edit: ChartEditSession) -> some View {
        VStack(spacing: 8) {
            if edit.scope == .all {
                HStack(spacing: 8) {
                    PLButton(title: "Versions", variant: .secondary, icon: "history") { withEdit { $0.send(.openVersions) } }
                    PLButton(title: "Edit as text", variant: .secondary, icon: "type") { leave(.text) }
                    Spacer()
                }
            }
            HStack(spacing: 2) {
                EditTool(icon: "undo-2", label: "Undo", enabled: edit.canUndo) { withEdit { $0.undo() } }
                EditTool(icon: "redo-2", label: "Redo", enabled: edit.canRedo) { withEdit { $0.redo() } }
                EditTool(icon: "rotate-ccw", label: "Revert", enabled: edit.hasChanges) { withEdit { $0.revert() } }
                Spacer(minLength: 4)
                if edit.moving != nil {
                    PLButton(title: "Cancel move", variant: .plain) { withEdit { $0.send(.cancelMove) } }.fixedSize()
                } else {
                    Text(editStatus(edit)).plText(.footnote, color: PLColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7).accessibilityIdentifier("edit-status")
                }
                PLButton(title: "Save") { save(song) }.disabled(!edit.hasChanges).fixedSize().padding(.leading, 6)
            }
            .padding(.horizontal, 6).padding(.vertical, 5)
            .plGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

/// One of the edit bar's tools: an icon over a small label, dimmed while there is nothing for it to do.
private struct EditTool: View {
    let icon: String
    let label: String
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                PLIcon(name: icon, size: 18, color: PLColor.textPrimary)
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(PLColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(minWidth: 50, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(plLocalizedString(label))
    }
}

/// One of the five dock buttons: a value (key, capo fret) or an icon over a small label.
struct DockButton: View {
    let label: String
    var value: String?
    var icon: String?
    var active = false
    /// The bar's beats, drawn in the label's place while the click plays: `beat` is lit, beat 1 in gold.
    var beats: Int?
    /// Every how many beats a long dot is drawn after the first; 0 for the first alone (6/8 draws beats 1 and 4 long).
    var group = 0
    var beat = -1
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if let icon {
                    PLIcon(name: icon, size: 21, color: active ? PLColor.textOnAccent : PLColor.textPrimary)
                } else {
                    Text(value ?? "").font(PLFont.sans(700, 17, relativeTo: .body)).foregroundStyle(active ? PLColor.textOnAccent : PLColor.chord)
                }
                plLocalized(label).font(PLFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(active ? PLColor.textOnAccent : PLColor.textPrimary).opacity(0.85)
                    .opacity(beats == nil ? 1 : 0)
                    .overlay { if let beats { beatDots(beats) } }
            }
            // One line: where the dock has too little room, the words get smaller rather than break.
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 50)
            // A large label nearly fills its button, and a capsule's curve would leave its first and last letters off the colour.
            .background(active ? PLColor.accentFill : .clear, in: typeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule()))
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityLabel(value.map { "\(plLocalizedString(label)), \($0)" } ?? plLocalizedString(label))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func beatDots(_ beats: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<beats, id: \.self) { i in
                let long = i == 0 || (group > 0 && i % group == 0)
                // The lit beat and the downbeat read on every theme's fill in its label color; the downbeat is the longer dot.
                Capsule().fill(i == beat ? PLColor.textOnAccent : PLColor.textOnAccent.opacity(0.35))
                    .frame(width: long ? 10 : 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}
