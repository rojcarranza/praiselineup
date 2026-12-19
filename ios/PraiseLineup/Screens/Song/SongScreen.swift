import SwiftUI
import UIKit

enum SongSheet: Identifiable, Hashable {
    case key, capo, display, listen, sound
    case chord(String)
    /// Song order (PLS-750): the order the song is played in, which a leader changes for the team.
    case order
    /// The tempo ladder's start and step (PLS-751).
    case ladder
    /// Edit chart (PLS-112): a chord's menu, a word's menu, the chord picker, the word editor and the saved versions.
    case chordMenu(ChartChordTarget)
    case pickChord(ChartChordPick)
    case editWord(ChartWordTarget)
    case versions
    /// A typed note on a line or a section's heading: its section and line (`LineNote.heading`).
    case note(section: Int, line: Int)
    var id: String {
        switch self {
        case .key: "key"
        case .capo: "capo"
        case .display: "display"
        case .listen: "listen"
        case .sound: "sound"
        case .order: "order"
        case .chord(let c): "chord-\(c)"
        case .ladder: "ladder"
        case .chordMenu(let t): "chord-menu-\(t.anchor.id)"
        case .pickChord(let p): "pick-\(p.id)"
        case .editWord(let w): "edit-word-\(w.anchor.id)-\(w.offset)"
        case .versions: "versions"
        case .note(let section, let line): "note-\(section)-\(line)"
        }
    }
    /// The sheets with a text field leave room for the keyboard.
    var takesTyping: Bool { if case .pickChord = self { true } else if case .editWord = self { true } else if case .note = self { true } else { false } }
}

/// The song chart (PRD 7.3): title, badges, the fitted chart, Mark ready (opened from This Sunday only), and the five-button dock with its sheets.
/// Drummers get the tempo panel instead of the dock; vocals start with lyrics only.
struct SongScreen: View {
    /// The setlist a chart is opened from, which decides whose version of the song it shows.
    enum Setlist: Hashable, Codable {
        /// This Sunday's, whichever date that is now.
        case thisSunday
        /// A date's, opened from its page: This Sunday's own page, or a later or earlier date's.
        case date(String)
    }

    var focus: Binding<Bool>?
    /// Opened from a date's setlist: the chart as that date's lineup plays it (its key, tempo, time and note), Prev and Next go through that
    /// setlist, and the drummer's Save for team and a leader's key for the team set that date's, while the date is still to come. From This
    /// Sunday, Mark ready shows under the chart and a leader can share a drawing or note on its lineup song. nil is the Library: a song is not
    /// being practised for a date there, so it has none of these.
    var setlist: Setlist?

    @Environment(ChurchStore.self) var store
    @Environment(SyncEngine.self) var sync
    @Environment(SpotifyAccount.self) var spotify
    @Environment(SpotifyPlayback.self) var playback
    @Environment(AppleMusicPlayback.self) var appleMusic
    @Environment(DisplaySettings.self) var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) var typeSize
    @Environment(\.displayScale) private var displayScale
    /// At the accessibility text sizes the chord sheet's drawing, key of fingers and instrument switch stack taller than an automatic sheet, so it opens full height and nothing is cut off.
    private var chordSheetNeedsRoom: Bool { if case .chord = openSheet, typeSize.isAccessibilitySize { true } else { false } }
    /// A chord sheet opens a little higher than an automatic sheet, for every instrument, so a guitar or ukulele drawing with its string names and key of fingers shows "Swipe for other fingerings" whole and switching instruments keeps the sheet still.
    private var chordSheetIsTall: Bool { if case .chord = openSheet { true } else { false } }
    @State var currentID: String
    @Environment(RecordingSession.self) var recording
    /// Times this song from its recording by itself (PLS-767 part 3).
    @Environment(ChordTimer.self) var timer
    @Environment(RecentlyOpened.self) private var recentlyOpened
    @State private var removing: Song?
    @Environment(\.dismiss) private var dismiss
    @Environment(LeaveGate.self) private var gate
    @State var sheet: SongSheet?
    // Which pick Listen opens on (the strip's switch asks for the sing-along choice when the song has none yet), and whether it opens on the results with the saved pick kept aside (the strip's Change recording).
    @State var listenOpening: (mode: RecordingMode, changing: Bool) = (.recording, false)
    /// The Draw button: with it on a finger draws on the chart as well as Apple Pencil, and Apple's tool picker shows.
    @State var drawing = false
    /// Apple's tool picker floats over the page (an iPad's palette, an iPhone's pen button), as the drawing canvas last heard when it showed;
    /// docked along an edge it does not.
    @State var paletteFloats = false
    /// While Draw is on where the tool picker floats, it sits at the bottom over the dock, so the dock and the strips that go with it move
    /// under the top bar, clear of it. Done puts them back.
    var controlsOnTop: Bool { drawing && paletteFloats }
    /// The Clear drawing alert is up (PLS-461).
    @State private var clearingInk = false
    /// Edit chart (PLS-112): the draft while the chart is edited by tapping, nil while it is read.
    @State var edit: ChartEditSession?
    /// Done, or Edit as text, with unsaved changes: Save, Discard changes or Keep editing.
    @State var leaving: EditLeave?
    @State var textEditorShown = false
    /// What the last Save kept, read beside Save until the next change.
    @State var savedNote: String?
    @State var chartArea: CGSize = .zero
    /// The room between the top bar and the tab bar: the chart's area and the controls under it together.
    @State private var pageHeight: CGFloat = 0
    /// The folded drum strip's height, where the drummer's full panel opens from while Draw puts the controls on top.
    @State private var drumStripHeight: CGFloat = 0
    /// The controls' height on the page, their bottom margin included.
    @State private var controlsHeight: CGFloat = 0
    /// The practice loop's offer or panel's height over the chart, 0 while neither shows.
    @State private var loopControlsHeight: CGFloat = 0
    @State var headerHeight: CGFloat = 0
    @State var layout = ChartLayout(size: 18, pages: [[[]]])
    @State var largestSize = ChartFitter.largestSize
    @State var page = 0
    @State var scroll = ScrollPosition(edge: .top)
    @State var scrollY: CGFloat = 0
    /// Edit chart keeps its help text in view above its bar from its opening until the person moves the chart or changes the draft (issue
    /// #845): at the largest text sizes a long title puts the help text under the bar. This holds the chart's offset when Edit chart opened,
    /// nil once the person takes over.
    @State var helpKeptFrom: CGFloat?
    /// Where Edit chart's help text ends on the chart.
    @State var helpBottom: CGFloat = 0
    /// Whether the chart moves by itself while the click plays (PLS-400).
    @State var follow = ChartFollow()
    @State private var appliedLaunchState = false
    /// Where each chord falls in time, read from the song's chart when it changes; nil for a song with no chord (nothing lights then).
    @State var timeline: ChordTimeline?
    /// The chord sounding now while the click plays: lit on the chart, which follows it.
    @State var lit: InkAnchor?
    /// The light's catch-up after a tap on a section's name (PLS-706 part 4); cleared whenever the click starts over.
    @State var catchUp = ChordCatchUp()
    /// The parts of the recording that plays (`SongParts`) for its bar's buttons and the chart's section names, and the parts already read, so a bar
    /// that comes back after a lost link does not ask LRCLIB again.
    @State var parts: [SongPart] = []
    @State var partsKept: [PartsKey: [SongPart]] = [:]
    /// While the click plays, its tempo bar (a drummer's full tempo panel) shows over the chart only until 3 s after the count-in or
    /// the last touch on it, so it does not take the song's room (PLS-31). Each touch counts up and starts the 3 s again.
    @State var barShown = false
    @State var barTouch = 0
    /// The practice loop and tempo ladder (PLS-751), and a count that restarts the wait before an untaken Loop offer goes.
    @State var practiceLoop = PracticeLoop()
    @State var loopOfferTouch = 0
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOver
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    let metronome = MetronomeEngine.shared

    enum EditLeave { case done, text }

    /// Height of the Mark ready row under the chart, kept out of the fitted area.
    private static let readyBlock: CGFloat = 76
    private static let pageDots: CGFloat = 30
    private static let minimumFitHeight: CGFloat = 240
    /// The most of the page, between the top bar and the tab bar, the controls under the chart take; past it they scroll in their own
    /// area. At accessibility text sizes on a small iPhone or an iPhone turned sideways, the Listen strip and the dock otherwise filled
    /// the page, and no line of the chart could be scrolled into view (PLS-827).
    private static let controlsShare: CGFloat = 2.0 / 3

    /// The drummer's full panel's room, its margin included: from the drum strip's chart-side edge to the page's far edge. Under the chart
    /// it stops 8 points short of the top bar, so its scrolling area never meets the top bar's edge and reaches on under it.
    private var drumPanelRoom: CGFloat { controlsOnTop ? pageHeight - (controlsHeight - drumStripHeight - 8) : pageHeight - 8 }

    /// The click's bar's room over the chart: the chart's height less the practice loop's controls and 8 points at each end, so the bar
    /// stops short of the top bar as a drummer's panel does. At the largest text sizes on an iPhone turned sideways the bar, its words whole,
    /// is taller than the chart, and its play button and tempo went off the top of the screen.
    private var clickBarRoom: CGFloat { chartArea.height - 16 - (loopControlsHeight > 0 ? loopControlsHeight + 8 : 0) }

    static let barShowsFor: Duration = .seconds(3)

    /// Told the song the chart shows each time it changes, so the iPad's Sunday columns follow a drummer's Prev and Next.
    var onShown: ((String) -> Void)?

    init(songID: String, focus: Binding<Bool>? = nil, setlist: Setlist? = nil, onShown: ((String) -> Void)? = nil) {
        self.focus = focus
        self.setlist = setlist
        self.onShown = onShown
        _currentID = State(initialValue: songID)
    }

    /// Read by the id the song goes by now: the chart can open just before the song's first save is answered, and the answer renames it.
    /// A song that left the date's setlist while its chart is open shows as the library has it.
    private var current: Song? {
        let id = store.currentSongID(currentID)
        return lineupDate.flatMap { store.lineupSong(id, on: $0) } ?? store.song(id)
    }

    /// The date whose lineup the chart plays, by the id it goes by now; nil from the Library.
    var lineupDate: String? {
        switch setlist {
        case nil: nil
        case .thisSunday: store.thisSunday.id
        case .date(let id): store.state.currentServiceID(id)
        }
    }

    /// Opened from This Sunday's setlist, on This Sunday or on its date's own page.
    var fromThisSunday: Bool { lineupDate != nil && lineupDate == store.thisSunday.id }

    /// Where Save for team writes from this chart.
    var tempoPlace: TempoPlace {
        switch setlist {
        case nil: .library
        case .thisSunday: .thisSunday
        case .date(let id): .date(id)
        }
    }

    /// The date the leader's key for the team sets: one still to come, as a passed date's page sets nothing.
    var teamKeyDate: String? { lineupDate.flatMap { store.service($0) == nil ? nil : $0 } }

    var body: some View {
        if let song = current {
            content(song).removeSongDialog($removing, store: store) { dismiss() }
        } else {
            ContentUnavailableView("Song not found", systemImage: "music.note")
        }
    }

    // MARK: Derived state

    private struct FitInputs: Equatable {
        var songID: String, chordPro: String, key: String, capo: Int, lyricsOnly: Bool, showNotes: Bool, diagrams: Bool, nashville: Bool, fit: Bool, size: Int?,
            columns: Int
        var area: CGSize, headerHeight: CGFloat, smallest: Int, typeSize: DynamicTypeSize, scale: CGFloat, wide: Bool
        var marks: [ChordMark], added: [AddedChord], editing: Bool, notes: [LineNote], ready: Bool, progressTail: CGFloat
    }

    private var wide: Bool { sizeClass == .regular }
    var margin: CGFloat { wide ? 32 : 20 }

    private func inputs(_ song: Song, _ prefs: SongPrefs) -> FitInputs {
        FitInputs(
            songID: song.id, chordPro: edit?.song.chordPro ?? song.chordPro, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs),
            showNotes: prefs.showNotes, diagrams: prefs.showDiagrams == true, nashville: numbers(prefs),
            fit: prefs.fit, size: prefs.size, columns: prefs.columns, area: chartArea, headerHeight: headerHeight,
            smallest: settings.smallestTextSize, typeSize: typeSize, scale: displayScale, wide: wide, marks: edit?.marks ?? store.shownMarks(for: song),
            added: edit?.added ?? store.shownAddedChords(for: song), editing: edit != nil,
            notes: edit == nil ? store.shownLineNotes(song.id) : [], ready: showsReady(song), progressTail: progressBlock(song, prefs))
    }

    func showsReady(_ song: Song) -> Bool { fromThisSunday && edit == nil && store.isOnThisSunday(song.id) }

    /// The person's progress mark shows at the end of the chart, never while editing.
    var showsProgress: Bool { edit == nil }

    /// The height `SongProgressRow` takes under the chart, kept free when the chart is fitted, as `readyBlock` is for Mark ready. Worked out
    /// from the row's parts at the person's text size, since the fit runs before the row is drawn. The Can play offer takes the marks' row.
    func progressBlock(_ song: Song, _ prefs: SongPrefs) -> CGFloat {
        guard showsProgress else { return 0 }
        let scale = UIFontMetrics(forTextStyle: .body).scaledValue(for: 1, compatibleWith: UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory))
        var height = 16 + 11 * 1.4 * scale + 10 + max(44, 15 * 1.3 * scale + 12)
        if let practice = prefs.practiceBpm, practice < song.bpm { height += 10 + 15 * 1.4 * scale }
        return height
    }

    /// Editing, the chords are what is edited, so they show whatever the person reads otherwise.
    func lyricsOnly(_ prefs: SongPrefs) -> Bool { edit == nil && (prefs.lyricsOnly ?? (settings.myPart != .chords)) }

    /// Spells the chords for the key this person plays in. Editing, the chart drawn is the team's song in its own key, whatever Sunday's lineup
    /// transposes it to, and the display still moves it to the person's key. The chart passes `nashville` to draw Nashville numbers when they are on.
    func display(_ song: Song, _ prefs: SongPrefs, nashville: Bool = false) -> ChordDisplay {
        ChordDisplay(writtenKey: edit?.song.key ?? song.key, key: song.chartKey(prefs), capo: prefs.capo, nashville: nashville)
    }

    /// Editing shows chord names, as marks and menus work on them; reading shows numbers when this song's Nashville numbers are on.
    func numbers(_ prefs: SongPrefs) -> Bool { edit == nil && prefs.nashville == true }

    private func refit(_ song: Song, _ prefs: SongPrefs) {
        // The header's height arrives a frame after the area; fitting before it fitted a chart that is then fitted again.
        guard chartArea.width > 0, headerHeight > 0 else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(
            sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs),
            showNotes: prefs.showNotes, credits: song.credits, traits: traits, beatsPerBar: song.beatsPerBar, displayScale: displayScale)
        let width = chartArea.width - margin * 2
        let height = chartArea.height - headerHeight - 12
        let smallest = CGFloat(settings.smallestTextSize)
        // Too little room to fit anything (the drummer's panel on an iPhone): scroll at the smallest size instead of paging. The fit does the
        // same where a page would be too short for one of its lines (`shortPagesScroll`), which would run on under the page dots.
        // Editing, the chart scrolls in one column at the person's size, like a document, so every chord stays in reach.
        let editing = edit != nil
        let fit = prefs.fit && height >= Self.minimumFitHeight && !editing
        let fixed = prefs.fit && !editing ? (fit ? nil : smallest) : CGFloat(prefs.size ?? (wide ? 20 : 18))
        let area = CGSize(width: width, height: max(height, 100))
        let tail = (showsReady(song) ? Self.readyBlock : 0) + progressBlock(song, prefs)
        let largest = UIDevice.current.userInterfaceIdiom == .phone ? ChartFitter.iphoneFitLimit : ChartFitter.largestSize
        let new = fitter.layout(
            in: area, smallest: smallest, columns: editing ? 1 : prefs.columns, fit: fit, fixedSize: fixed, tail: tail, pageInset: Self.pageDots,
            maxColumns: 3, linesStayWhole: true, largest: largest, shortPagesScroll: true)
        if new != layout {
            layout = new
            page = min(page, max(new.pages.count - 1, 0))
        }
        largestSize = fitter.largestWholeSize(from: ChartFitter.largestSize, smallest: smallest, columns: prefs.columns, in: area)
    }

    // MARK: Body

    /// Under the chart: Edit chart's bar while editing; otherwise the Listen strip and the dock, or a drummer's tempo panel. Over it while
    /// Draw is on where the tool picker floats (`controlsOnTop`).
    @ViewBuilder private func controls(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>, floats: Bool) -> some View {
        let part = settings.myPart
        VStack(spacing: 8) {
            if let edit {
                editBar(song, edit)
            } else {
                // A drummer's full panel opens upward over the strip but does not always cover it: at large text sizes the strip's top
                // showed above the panel, cut through its title. So the strip goes out of sight with the folded drum strip while the panel
                // is open; with the controls on top the panel opens downward from the folded strip and leaves the Listen strip in sight.
                let stripCovered = part == .drums && floats && barShown && !controlsOnTop
                ListenStrip(
                    song: song, chartKey: song.chartKey(prefs),
                    onOpenListen: {
                        listenOpening = ($0, $1)
                        sheet = .listen
                    },
                    onPlayInOriginal: {
                        if let original = song.originalKey { store.update(song.id) { $0.choose(original, on: song) } }
                    }, parts: parts
                )
                .opacity(stripCovered ? 0 : 1).accessibilityHidden(stripCovered)
                if part == .drums && floats {
                    // While the click plays the chart fits above the strip, and the full panel opens over the chart in the strip's place.
                    drumStrip(song, prefs)
                        .opacity(barShown ? 0 : 1).accessibilityHidden(barShown)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { drumStripHeight = $0 }
                } else if part == .drums {
                    drumPanel(song, prefs, bpm: bpm)
                } else {
                    if clicking && !floats { metronomeBar(song, prefs, bpm: bpm) }
                    dock(song, prefs)
                }
            }
        }
        .controlsWidth(wide: wide)
        .frame(maxWidth: .infinity)
    }

    private func measuredLoopControls(_ song: Song, _ prefs: SongPrefs) -> some View {
        loopControls(song, prefs).scrollsPast(chartArea.height / 2, endMargin: 8).controlsWidth(wide: wide)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { loopControlsHeight = $0 })
    }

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
        // The click's bar floats over the chart, so the chart keeps its fit and its text size while the bar comes and goes. It sits on the dock's side.
        .overlay(alignment: controlsOnTop ? .top : .bottom) {
            VStack(spacing: 8) {
                // The practice loop (PLS-751) sits on the chart's side of the click's bar; past half the chart's height it scrolls, so
                // at the largest text sizes its close button and Again stay in reach.
                if !controlsOnTop { measuredLoopControls(song, prefs) }
                if part != .drums && floats && barShown {
                    metronomeBar(song, prefs, bpm: bpm)
                        .simultaneousGesture(TapGesture().onEnded { barTouch += 1 })
                        // A drag that scrolls the bar is a touch on it too, so the bar does not fold under the finger.
                        .scrollsPast(clickBarRoom, endMargin: 0) { barTouch += 1 }
                        .controlsWidth(wide: wide)
                        .transition(barTransition)
                }
                if controlsOnTop { measuredLoopControls(song, prefs) }
            }
            .padding(.bottom, controlsOnTop ? 0 : 8)
            .animation(reduceMotion ? nil : PLMotion.easeOut, value: practiceLoop.state)
        }
        .background(PLColor.surfaceCard)
        // On an iPhone the pen button the tools fold into floats over the tab bar's first tab, Sunday, so the bar starts beside it while Draw is on.
        .tabBarBesidePenButton(controlsOnTop)
        // The inset keeps one height on either edge, so the chart's measured area (`chartArea`, which feeds the fit) does not change when Draw moves the controls.
        .safeAreaInset(edge: controlsOnTop ? .top : .bottom, spacing: 0) {
            controls(song, prefs, bpm: bpm, floats: floats)
                .scrollsPast(pageHeight * Self.controlsShare, endMargin: 8)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { controlsHeight = $0 }
                // Outside the controls' scrolling area, so a drummer's full panel opens whole over the chart when the controls scroll.
                .overlay(alignment: .bottom) {
                    if edit == nil, part == .drums, floats, barShown {
                        drumPanel(song, prefs, bpm: bpm)
                            .simultaneousGesture(TapGesture().onEnded { barTouch += 1 })
                            .fixedSize(horizontal: false, vertical: true)
                            .controlsWidth(wide: wide)
                            // Taller than its room (an iPhone turned sideways at the largest text sizes), the panel's first row opened off the
                            // top of the screen; past its room it scrolls instead, ending softly 8 points short of the page's edge.
                            // A drag that scrolls the panel is a touch on it too: the panel folded under the finger 3 s after it opened.
                            .scrollsPast(drumPanelRoom, endMargin: 8) { barTouch += 1 }
                            // The drum strip is the last of the controls, 8 points above the inset's bottom, where the panel's own 8-point margin
                            // puts the panel's bottom: it opens from the strip's chart-side edge, upward over the chart under the chart, downward
                            // over it while Draw puts the controls on top.
                            .alignmentGuide(.bottom) { d in controlsOnTop ? d[.top] + drumStripHeight + 8 : d[.bottom] }
                            .transition(barTransition)
                    }
                }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { pageHeight = $0 }
        // Nothing here takes typing. On an iPad rotated after launch, UIKit can report a keyboard that is not there, which would lift the dock and shrink the chart.
        .ignoresSafeArea(.keyboard)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(edit == nil ? "" : "Edit chart")
        .navigationBarBackButtonHidden(edit != nil)  // Editing, the way out is Done, which asks about unsaved changes.
        .holdsUnsavedWork(.chartEdit, edit?.hasChanges == true, in: gate)
        .toolbar {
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
            // A song shared under an open licence (CC BY 3.0 or 4.0) can always be taken out as text; the licence forbids locking it away.
            if edit == nil, !drawing, song.isOpenLicence {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: song.sharedText, subject: Text(song.title)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .medium)).foregroundStyle(PLColor.textPrimary)
                            .frame(width: 34, height: 34).background(PLColor.surfaceSunken, in: Circle()).frame(
                                minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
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
                let key = song.chartKey(prefs)
                let only = lyricsOnly(prefs)
                inkStepButton(
                    "undo-2", label: "Undo drawing", id: "song-ink-undo", enabled: store.canUndoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                ) {
                    store.undoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                }
                inkStepButton(
                    "redo-2", label: "Redo drawing", id: "song-ink-redo", enabled: store.canRedoInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                ) {
                    store.redoInk(for: song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                }
                inkStepButton(
                    "trash", label: "Clear drawing", id: "song-ink-clear", enabled: store.hasInk(song.id, key: key, capo: prefs.capo, lyricsOnly: only)
                ) {
                    clearingInk = true
                }
            }
            if edit == nil {
                // Draw: ink on the chart, kept on this device. Apple Pencil draws at once; this button lets a finger draw too.
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        drawing.toggle()
                    } label: {
                        PLIcon(name: drawing ? "check" : "pen-tool", size: 17, color: drawing ? PLColor.textOnAccent : PLColor.textPrimary).frame(
                            width: 34, height: 34
                        )
                        .background(drawing ? PLColor.accentFill : PLColor.surfaceSunken, in: Circle()).frame(
                            minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                    }
                    .accessibilityLabel(drawing ? "Done drawing" : "Draw").accessibilityIdentifier("song-draw")
                }
                .sharedBackgroundVisibility(.hidden)
                if !drawing {
                    // Listen: the song in Spotify, for everyone (PLS-64).
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            listenOpening = (.recording, false)
                            sheet = .listen
                        } label: {
                            PLIcon(name: "headphones", size: 17, color: PLColor.textPrimary).frame(width: 34, height: 34)
                                .background(PLColor.surfaceSunken, in: Circle()).frame(minWidth: PLLayout.hitMin, minHeight: PLLayout.hitMin)
                        }
                        .accessibilityLabel("Listen").accessibilityIdentifier("song-listen")
                    }
                    .sharedBackgroundVisibility(.hidden)
                    // Edit chart (PLS-112): everyone marks chords on their own chart by tapping; a leader also changes the team's chart here, or
                    // in the text editor one tap further.
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            startEditing(song)
                        } label: {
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
        .plSheet(
            item: shownSheet,
            detent: openSheet == .key || openSheet == .sound
                ? .medium
                : openSheet == .listen || openSheet == .versions || openSheet == .display || openSheet == .order || openSheet?.takesTyping == true
                    || chordSheetNeedsRoom ? .large : chordSheetIsTall ? .tall : .auto,
            takesTyping: openSheet?.takesTyping == true, smokeItems: [.key, .capo, .display, .listen, .sound, .chord("G"), .order, .ladder, .versions]
        ) { item in sheetView(item, song: song, prefs: prefs) }
        // An alert, not a dialog: a dialog opens as a popover over the chart and leaves out Keep editing.
        .alert("Save your changes?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } })) {
            Button("Save") {
                save(song)
                finishLeaving()
            }
            Button("Discard changes", role: .destructive) { finishLeaving() }
            Button("Keep editing", role: .cancel) { leaving = nil }
        } message: {
            let msg =
                edit?.songChanged == true
                ? String(localized: "You changed everyone's chart and have not saved.") : String(localized: "You changed the chart and have not saved.")
            Text(msg)
        }
        // An alert, so Cancel and the destructive choice sit where the others do; Undo brings the drawing back until the person leaves the song.
        .alert("Clear your drawing?", isPresented: $clearingInk) {
            Button("Cancel", role: .cancel) {}
            Button("Clear drawing", role: .destructive) {
                store.clearInk(for: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs))
            }
        } message: {
            Text(clearMessage(song, prefs))
        }
        // Edit as text: today's editor, over the chart, for pasting a whole song or adding sections.
        .navigationDestination(isPresented: $textEditorShown) { SongEditorScreen(songID: song.id) }
        .onChange(of: inputs(song, prefs), initial: true) { _, _ in refit(song, prefs) }
        // A recording belongs to the song on screen: Prev, Next or leaving the page stops it. The session decides.
        .onChange(of: currentID) { _, id in
            page = 0
            scroll.scrollTo(edge: .top)
            follow.send(.reset)
            recording.handle(.shown(songID: store.currentSongID(id)))
            recentlyOpened.opened(store.currentSongID(id))
            restartClickIfPlaying(song, prefs)
        }
        // The team changed the chart: each mark finds its chord again, or goes with one line of notice.
        .onChange(of: master.chordPro, initial: true) { _, _ in store.reconcileMarks(song.id, name: display(song, prefs).name(for:)) }
        .onAppear {
            recording.handle(.shown(songID: store.currentSongID(currentID)))
            applyLaunchState(song, prefs)
            store.noteSongOpened(inLineup: fromThisSunday)
            recentlyOpened.opened(store.currentSongID(currentID))
        }
        .onDisappear {
            if !textEditorShown { recording.handle(.shown(songID: nil)) }
            drawing = false
            store.endInkSteps()
            metronome.stop(for: clickOwner)
            store.clearMarkNotice(song.id)
        }
        .task(id: barTouch) { await hideBarLater() }
        // Each phone times the song by itself from its recording: asked when the song shows, and again when its chart or recording pick changes.
        .task(id: timingWanted(song)) { await wantTiming(song) }
        .onChange(of: timelineInput(song), initial: true) { _, _ in
            let chart = timedChart(song)
            timeline = ChordTimeline(sections: chart.sections.anchoredToChart.playing(in: chart.order), beatsPerBar: song.beatsPerBar)
            lit = nil
            catchUp = ChordCatchUp()
            follow.send(.song(hasTimeline: timeline != nil, drums: part == .drums))
        }
        .onChange(of: part) { _, new in follow.send(.song(hasTimeline: timeline != nil, drums: new == .drums)) }
        .onChange(of: bandSource(song, prefs)) { _, _ in bandFollowsChart(song, prefs, drummer: settings.myPart == .drums) }
        .onChange(of: lightOn(prefs), initial: true) { _, on in follow.send(.pill(on)) }
        .onChange(of: clicking, initial: true) { _, on in follow.send(.click(on)) }
        // Another song, the click stopping or leaving the page ends a loop (PLS-751).
        .onChange(of: currentID) { endPracticeLoop(song) }
        .onChange(of: currentID, initial: true) { _, id in onShown?(id) }
        .onChange(of: clicking) { _, on in
            if !on { practiceLoop.handle(.stop) }
        }
        .onDisappear { practiceLoop.handle(.stop) }
        .task(id: loopOfferTouch) { await expireLoopOffer() }
        .task(id: practiceLoop.isLooping ? practiceLoop.section : nil) { await watchLoopPasses(song) }
        .onChange(of: drawing) { _, on in follow.send(.drawing(on)) }
        // While the click plays the chord sounding is lit and the chart follows it, from the audio clock, not a timer of the screen's own.
        .task(id: playing ? timeline : nil) { await followClick() }
        // The recording's parts, for the bar's buttons: read while a recording plays.
        .task(id: partsWanted(song)) { await loadParts(song) }
        // Two minutes of the click or the band on this song in a day count as practice (Today's practice).
        .logsPractice(songID: store.currentSongID(currentID), playing: clicking)
        .onChange(of: lit) { _, new in followChordPage(new) }
        .onChange(of: voiceOver) { _, on in
            if on { barShown = true }
            barTouch += 1
        }
        .background {
            // A song with chord beats follows its chords instead (`followChord`), so the time-based scroll leaves it alone.
            if playing && lightOn(prefs) && part != .drums && timeline == nil {
                TimelineView(.periodic(from: .now, by: 1 / 30)) { ctx in
                    Color.clear.onChange(of: ctx.date) { _, date in autoScrollTick(date, song: song, prefs: prefs) }
                }
            }
        }
    }

    // MARK: Launch state (screenshots and tests)

    private func applyLaunchState(_ song: Song, _ prefs: SongPrefs) {
        guard !appliedLaunchState, LaunchRoute.current.songID == song.id else { return }
        appliedLaunchState = true
        let state = LaunchState.current
        if state.flag("playing") == true { toggleClick(song, prefs) }
        // `loop=<section>` loops that section (its place in the chart, from 0) once the click plays, and `ladder=1` turns the tempo ladder on.
        if let section = state.int("loop") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                practiceLoop.handle(.tagTapped(section: section))
                apply(practiceLoop.handle(.loop), song)
                if state.flag("ladder") == true {
                    apply(practiceLoop.handle(.ladder(on: true, target: song.bpm, saved: prefs.practiceBpm)), song)
                }
            }
        }
        if state.flag("focus") == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focus?.wrappedValue = true } }
        if let p = state.int("page") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { page = p } }
        // `edit=me` or `edit=all` opens Edit chart in that scope, for tests and pictures.
        if let scope = state["edit"] { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { startEditing(song, scope: scope == "all" ? .all : .me) } }
        if let s = state["sheet"] {
            let parts = s.split(separator: ":", maxSplits: 1).map(String.init)
            let item: SongSheet? =
                switch parts[0] {
                case "key": .key
                case "capo": .capo
                case "display": .display
                case "sound": .sound
                case "order": .order
                case "chord": parts.count > 1 ? .chord(parts[1]) : nil
                default: nil
                }
            if let item { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sheet = item } }
        }
    }
}

extension View {
    /// The width of the dock and what goes with it (the Listen strip, the click's bar, a drummer's panel, Edit chart's bar): the song's
    /// column less 12 points each side, and on an iPad at most 500 points. An iPad's column can be narrower than 524 points, as upright
    /// with the Library beside the song (461 on an iPad Pro 11), where without the margin the dock touched both of its edges.
    fileprivate func controlsWidth(wide: Bool) -> some View {
        frame(maxWidth: wide ? 500 : .infinity).padding(.horizontal, 12)
    }

    /// Shows the view at its own height while that is at most `limit`, and in a scrolling area `limit` tall, starting at its top, once
    /// it is taller. Below the limit it is not in a scroll view at all, so the controls keep the layout they had before the limit, with
    /// nothing clipped and no scroll view taking their drags. `endMargin` is the empty space under the view, where its shadows fall.
    /// `onScroll` runs as a scroll starts, moves on its own or stops.
    fileprivate func scrollsPast(_ limit: CGFloat, endMargin: CGFloat, onScroll: @escaping () -> Void = {}) -> some View {
        modifier(ScrollsPastLimit(limit: limit, endMargin: endMargin, onScroll: onScroll))
    }
}

private struct ScrollsPastLimit: ViewModifier {
    var limit: CGFloat
    var endMargin: CGFloat
    var onScroll: () -> Void
    /// The view's own height, read in either form: a vertical scroll view lets its content take its own height too.
    @State private var height: CGFloat = 0
    /// The edges of the scrolling area that have more of the view past them.
    @State private var cut: Edge.Set = []
    /// How far past the scrolling area's sides a control's shadow still shows: the drum strip's raised shadow is 20 points soft.
    private static let shadowReach: CGFloat = 40

    func body(content: Content) -> some View {
        let measured = content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        if limit > 0, height + endMargin > limit + 1 {
            ScrollView { measured }
                // The scroll view's own clip cut the drum strip's shadow off at its sides and bottom, drawing a pale box around the strip.
                .scrollClipDisabled()
                .frame(height: limit - endMargin)
                // Cut where rows scroll out of sight, at the top and bottom only. The sides stay open, and at the end the margin under the
                // area fades out, so a shadow ends softly there.
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: endMargin)
                            .opacity(cut.contains(.bottom) ? 0 : 1)
                    }
                    .padding(.bottom, -endMargin)
                    .padding(.horizontal, -Self.shadowReach)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                .onScrollGeometryChange(
                    for: Edge.Set.self,
                    of: { geometry in
                        var cut: Edge.Set = []
                        if geometry.visibleRect.minY > 1 { cut.insert(.top) }
                        if geometry.visibleRect.maxY < geometry.contentSize.height - 1 { cut.insert(.bottom) }
                        return cut
                    }
                ) { _, now in cut = now }
                .onScrollPhaseChange { _, _ in onScroll() }
                // A row the edge cuts through fades into the page, so it reads as more to scroll to; cut sharp, the strip's
                // half rows read as a drawing fault, and a chart line just past the edge ran into them.
                .overlay(alignment: .top) { fade(.top) }
                .overlay(alignment: .bottom) { fade(.bottom) }
                // The margin sits under the scrolling area, not in it. A scroll view whose edge meets the tab bar's reaches on under the
                // tab bar: there a control scrolled out of sight took a tap meant for the chart beside the tab bar, and drew its glass.
                .padding(.bottom, endMargin)
        } else {
            measured.padding(.bottom, endMargin)
        }
    }

    private func fade(_ edge: Edge) -> some View {
        LinearGradient(
            colors: [PLColor.surfaceCard, PLColor.surfaceCard.opacity(0)],
            startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: 24)
        // As wide as the shadows reach: stopping at the area's sides, it cut a hard notch into a tempo panel's shadow.
        .padding(.horizontal, -Self.shadowReach)
        .opacity(cut.contains(Edge.Set(edge)) ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
