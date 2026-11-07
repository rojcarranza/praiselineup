import SwiftUI
import UIKit

enum SongSheet: Identifiable, Hashable {
    case key, capo, display, listen, sound, chord(String)
    var id: String {
        switch self { case .key: "key"; case .capo: "capo"; case .display: "display"; case .listen: "listen"; case .sound: "sound"; case .chord(let c): "chord-\(c)" }
    }
}

/// The song chart (PRD 7.3): title, badges, the fitted chart, Mark ready (opened from This Sunday only), and the five-button dock with its sheets.
/// Drummers get the tempo panel instead of the dock; vocals start with lyrics only.
struct SongScreen: View {
    var focus: Binding<Bool>?
    /// Opened from This Sunday: the chart as the lineup says it is played, the drummer's Save for team sets this Sunday's tempo, and Mark ready
    /// shows under the chart. From the Library a song is not being practised for a Sunday, so it has no Mark ready.
    var inLineup = false

    @Environment(ChurchStore.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var currentID: String
    @State private var sheet: SongSheet?
    /// The Draw button: with it on a finger draws on the chart as well as Apple Pencil, and Apple's tool picker shows.
    @State private var drawing = false
    @State private var chartArea: CGSize = .zero
    @State private var headerHeight: CGFloat = 0
    @State private var layout = ChartLayout(size: 18, pages: [[[]]])
    @State private var largestSize = ChartFitter.largestSize
    @State private var page = 0
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var scrollY: CGFloat = 0
    @State private var userScrolling = false
    @State private var lastTick: Date?
    @State private var pageElapsed: TimeInterval = 0
    @State private var appliedLaunchState = false
    /// While the click plays, its tempo bar (a drummer's full tempo panel) shows over the chart only until 3 s after the count-in or
    /// the last touch on it, so it does not take the song's room (PLS-31). Each touch counts up and starts the 3 s again.
    @State private var barShown = false
    @State private var barTouch = 0
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let metronome = MetronomeEngine.shared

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
            content(song)
        } else {
            ContentUnavailableView("Song not found", systemImage: "music.note")
        }
    }

    // MARK: Derived state

    private struct FitInputs: Equatable {
        var songID: String, chordPro: String, key: String, capo: Int, lyricsOnly: Bool, showNotes: Bool, fit: Bool, size: Int?, columns: Int
        var area: CGSize, headerHeight: CGFloat, smallest: Int, typeSize: DynamicTypeSize, wide: Bool
    }

    private var wide: Bool { sizeClass == .regular }
    private var margin: CGFloat { wide ? 32 : 20 }

    private func inputs(_ song: Song, _ prefs: SongPrefs) -> FitInputs {
        FitInputs(songID: song.id, chordPro: song.chordPro, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes,
                  fit: prefs.fit, size: prefs.size, columns: prefs.columns, area: chartArea, headerHeight: headerHeight,
                  smallest: settings.smallestTextSize, typeSize: typeSize, wide: wide)
    }

    private func lyricsOnly(_ prefs: SongPrefs) -> Bool { prefs.lyricsOnly ?? (settings.myPart != .chords) }

    private func display(_ song: Song, _ prefs: SongPrefs) -> ChordDisplay {
        ChordDisplay(writtenKey: song.key, key: prefs.key ?? song.key, capo: prefs.capo)
    }

    private func refit(_ song: Song, _ prefs: SongPrefs) {
        // The header's height arrives a frame after the area; fitting before it fitted a chart that is then fitted again.
        guard chartArea.width > 0, headerHeight > 0 else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(sections: sections(song), display: display(song, prefs), lyricsOnly: lyricsOnly(prefs),
                                 showNotes: prefs.showNotes, credits: song.credits, traits: traits, beatsPerBar: song.beatsPerBar)
        let width = chartArea.width - margin * 2
        let height = chartArea.height - headerHeight - 12
        let smallest = CGFloat(settings.smallestTextSize)
        // Too little room to fit anything (the drummer's panel on an iPhone): scroll at the smallest size instead of paging.
        let fit = prefs.fit && height >= Self.minimumFitHeight
        let fixed = prefs.fit ? (fit ? nil : smallest) : CGFloat(prefs.size ?? (wide ? 20 : 18))
        let area = CGSize(width: width, height: max(height, 100))
        let new = fitter.layout(in: area, smallest: smallest, columns: prefs.columns, fit: fit, fixedSize: fixed, tail: inLineup ? Self.readyBlock : 0, pageInset: Self.pageDots,
                               maxColumns: 3, linesStayWhole: true)
        if new != layout { layout = new; page = min(page, max(new.pages.count - 1, 0)) }
        largestSize = fitter.largestWholeSize(from: ChartFitter.largestSize, smallest: smallest, columns: prefs.columns, in: area)
    }

    // MARK: Body

    @ViewBuilder private func content(_ song: Song) -> some View {
        let prefs = store.prefs(song.id)
        let part = settings.myPart
        let playing = metronome.isPlaying
        let floats = playing && !voiceOver
        let bpm = Binding<Int>(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) })
        // A GeometryReader's size is the room inside the safe area, whether the chart scrolls under the dock or is paged above it.
        GeometryReader { geo in
            VStack(spacing: 0) {
                if layout.isPaged { pagedChart(song, prefs) } else { scrollingChart(song, prefs) }
            }
            .onChange(of: geo.size, initial: true) { _, size in chartArea = size }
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
        .background(PEColor.surfaceCard)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                ListenStrip(song: song) { sheet = .listen }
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
            .frame(maxWidth: wide ? 500 : .infinity)
            .padding(.horizontal, wide ? 0 : 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
        }
        // Nothing here takes typing. On an iPad rotated after launch, UIKit can report a keyboard that is not there, which would lift the dock and shrink the chart.
        .ignoresSafeArea(.keyboard)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let focus {
                ToolbarItem(placement: .topBarLeading) {
                    PEIconButton(icon: focus.wrappedValue ? "minimize-2" : "maximize-2", variant: .secondary, size: 34,
                                 label: focus.wrappedValue ? "Show setlist" : "Full screen chart") { withAnimation(PEMotion.easeOut) { focus.wrappedValue.toggle() } }
                }
                .sharedBackgroundVisibility(.hidden) // the design's plain circle, not a circle inside the bar's glass
            }
            // A song of my own can be given to a group I lead: the group gets its own copy (PRD L).
            if song.own == true, !store.groupsToAddTo.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(store.groupsToAddTo) { group in
                            Button(group.church.name) { store.copyToGroup(song.id, group: group.id) }
                        }
                    } label: {
                        PEIcon(name: "users", size: 17, color: PEColor.textPrimary).frame(width: 34, height: 34)
                            .background(PEColor.surfaceSunken, in: Circle()).frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin)
                    }
                    .accessibilityLabel("Add to a group").accessibilityIdentifier("song-add-to-group")
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // Draw: ink on the chart, kept on this device. Apple Pencil draws at once; this button lets a finger draw too.
            ToolbarItem(placement: .topBarTrailing) {
                Button { drawing.toggle() } label: {
                    PEIcon(name: drawing ? "check" : "pen-tool", size: 17, color: drawing ? PEColor.textOnAccent : PEColor.textPrimary).frame(width: 34, height: 34)
                        .background(drawing ? PEColor.accent : PEColor.surfaceSunken, in: Circle()).frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin)
                }
                .accessibilityLabel(drawing ? "Done drawing" : "Draw").accessibilityIdentifier("song-draw")
            }
            .sharedBackgroundVisibility(.hidden)
            // Listen: the song in Spotify, for everyone (PLS-64).
            ToolbarItem(placement: .topBarTrailing) {
                Button { sheet = .listen } label: {
                    PEIcon(name: "headphones", size: 17, color: PEColor.textPrimary).frame(width: 34, height: 34)
                        .background(PEColor.surfaceSunken, in: Circle()).frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin)
                }
                .accessibilityLabel("Listen").accessibilityIdentifier("song-listen")
            }
            .sharedBackgroundVisibility(.hidden)
            // The leader edits a church song in the song editor (piece 6); the starter hymns stay as charted.
            if store.isLeader && !song.starter {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: LibraryRoute.songEditor(song.id)) {
                        PEIcon(name: "pencil", size: 17, color: PEColor.textPrimary).frame(width: 34, height: 34)
                            .background(PEColor.surfaceSunken, in: Circle()).frame(minWidth: PELayout.hitMin, minHeight: PELayout.hitMin)
                    }
                    .accessibilityLabel("Edit song")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .peSheet(item: $sheet, detent: sheet == .key || sheet == .display || sheet == .sound ? .medium : sheet == .listen ? .large : .auto) { item in sheetView(item, song: song, prefs: prefs) }
        .onChange(of: inputs(song, prefs), initial: true) { _, _ in refit(song, prefs) }
        .onChange(of: currentID) { _, _ in page = 0; scroll.scrollTo(edge: .top) }
        .onAppear { applyLaunchState(song, prefs) }
        .onDisappear { drawing = false; if metronome.isPlaying { metronome.stop() } }
        .task(id: barTouch) { await hideBarLater() }
        .onChange(of: voiceOver) { _, on in
            if on { barShown = true }
            barTouch += 1
        }
        .background {
            if playing && prefs.autoScroll && part != .drums {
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
                    PEBadge(text: "\(store.words.notGroupKey) · back to \(song.key)", tone: .warning, icon: "undo-2")
                }
                .buttonStyle(PEPressStyle()).accessibilityLabel("\(store.words.notGroupKey). Back to \(song.key)")
            }
            if let other {
                // The same key with another capo is the one other way a drawing can be out of view here.
                let drawnIn = other.key != key ? "in \(other.key)" : other.capo > 0 ? "at capo \(other.capo)" : "without capo"
                let back = other.key != key ? other.key : other.capo > 0 ? "capo \(other.capo)" : "no capo"
                Button { store.update(song.id) { $0.key = other.key == song.key ? nil : other.key; $0.capo = other.capo } } label: {
                    PEBadge(text: "Drawn \(drawnIn) · back to \(back)", tone: .accent, icon: "pen-tool")
                }
                .buttonStyle(PEPressStyle()).accessibilityLabel("Drawn \(drawnIn). Back to \(back)").accessibilityIdentifier("song-ink-badge")
            }
            if sharedMine { PEBadge(text: "Shared with the \(store.words.group)", tone: .accent, icon: "users").accessibilityIdentifier("song-ink-shared-badge") }
            ForEach(theirs, id: \.noteID) { layer in
                PEBadge(text: "\(layer.authorFirstName)'s drawing", tone: .accent, icon: "pen-tool").accessibilityIdentifier("song-ink-teammate-badge")
            }
            if prefs.capo > 0 { PEBadge(text: capoDescription(key: key, capo: prefs.capo), tone: .accent) }
            if lyricsOnly { PEBadge(text: "Lyrics only") }
        }
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(song.title).peText(.displayS).lineLimit(1).accessibilityAddTraits(.isHeader)
                        Text(song.subtitle).peText(.subhead, color: PEColor.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if hasBadges { HStack(spacing: 6) { badges() } }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.title).peText(.displayM).accessibilityAddTraits(.isHeader)
                    Text(song.subtitle).peText(.subhead, color: PEColor.textSecondary).padding(.top, 2).padding(.bottom, 6)
                    if hasBadges { PEFlowLayout(alignment: .center, spacing: 6) { badges() }.padding(.bottom, 6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if settings.myPart == .drums, let note = song.stageNote {
                Text(note).font(PEFont.sans(500, 14, relativeTo: .subheadline)).foregroundStyle(PEColor.note)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PEColor.noteBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.vertical, 8)
            }
            Color.clear.frame(height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0 }
    }

    /// The Show notes switch hides drawings with the typed notes; Draw brings them up to draw on.
    private func inkShown(_ prefs: SongPrefs) -> Bool { prefs.showNotes || drawing }

    /// A later section that repeats an earlier one in full is drawn once and then reads "Chorus again", as in stage mode.
    private func sections(_ song: Song) -> [ChartSectionModel] { song.chart.sections.anchoredToChart }

    private func chart(_ song: Song, _ prefs: SongPrefs, columns: [[ChartSectionModel]], credits: Bool) -> some View {
        PEChordChart(sections: sections(song), display: display(song, prefs), lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes,
                     size: layout.size, columns: columns.count, columnsContent: columns, credits: credits ? song.credits : [],
                     footer: credits && inLineup ? AnyView(readyRow(song)) : nil,
                     onChordTap: { sheet = .chord($0) }, beatsPerBar: song.beatsPerBar, reportsInkFrames: true)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func readyRow(_ song: Song) -> some View {
        HStack {
            Spacer()
            PEReadyCheck(ready: Binding(get: { store.isReady(song.id) }, set: { store.setReady($0, for: song.id) }), large: true)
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
            .inkLayer(songID: song.id, key: prefs.key ?? song.key, capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size, draws: drawing, shown: inkShown(prefs))
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in scrollY = y }
        .onScrollPhaseChange { _, new in userScrolling = new == .interacting || new == .decelerating || new == .tracking }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func pagedChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            // The header takes the height it needs, so a tall one at the largest text sizes does not cut its title to one line (PREB-49). When too little is left to page the chart, refit scrolls it.
            header(song, prefs).fixedSize(horizontal: false, vertical: true).padding(.horizontal, margin).padding(.top, 4)
            TabView(selection: $page) {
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
        return PEFitRow(whenTooWide: .shrink) {
            DockButton(label: "Key", value: key) { sheet = .key }
            if part == .chords { DockButton(label: "Capo", value: prefs.capo > 0 ? "\(prefs.capo)" : "–") { sheet = .capo } }
            if metronome.isPlaying {
                // The tempo you hear and the beat, with beat 1 in gold. With the bar hidden a tap brings it back; with it shown a tap stops the click.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { ctx in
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
        .peGlass(in: Capsule())
        .accessibilityIdentifier("song-dock")
    }

    private func metronomeBar(_ song: Song, _ prefs: SongPrefs, bpm: Binding<Int>) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { ctx in
            let position = metronome.beatPosition(at: ctx.date)
            PEMetronomeBar(bpm: bpm, teamBpm: song.bpm, time: song.time, playing: metronome.isPlaying, beat: position?.beatInBar ?? -1,
                           countIn: position?.isCountIn == true, autoScroll: prefs.autoScroll,
                           onToggle: { toggleClick(song, prefs) }, onTap: { metronome.tap(); setPractice(metronome.bpm, song: song) },
                           onAutoScroll: { store.update(song.id) { $0.autoScroll.toggle() } },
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
                PEIconButton(icon: "music-2", variant: .secondary, size: 34, label: "Show chords", active: !lyricsOnly) { store.update(song.id) { $0.lyricsOnly = !lyricsOnly } }
                PEIconButton(icon: "type", variant: .secondary, size: 34, label: "Display") { sheet = .display }
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { ctx in
                let position = metronome.beatPosition(at: ctx.date)
                PETempoPanel(feel: song.feel, bpm: bpm, teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                             playing: metronome.isPlaying, beat: position?.beatInBar ?? -1,
                             nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" },
                             onToggle: { toggleClick(song, prefs) }, onTap: { metronome.tap(); setPractice(metronome.bpm, song: song) },
                             onPrev: index > 0 ? { currentID = songs[index - 1].id } : nil,
                             onNext: next.map { n in { currentID = n.id } },
                             onSaveTeam: { inLineup ? store.setLineupBpm(bpm.wrappedValue, for: song.id) : store.setTeamBpm(bpm.wrappedValue, for: song.id) })
            }
        }
    }

    private func drumStrip(_ song: Song, _ prefs: SongPrefs) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { ctx in
            DrumStrip(bpm: metronome.bpm, teamBpm: song.bpm, beats: metronome.beatsPerBar, group: metronome.meter.lightGroup, beat: metronome.beatPosition(at: ctx.date)?.beatInBar ?? -1,
                      onOpen: showBar, onStop: { toggleClick(song, prefs) })
        }
    }

    /// One tap starts the click at the song's tempo, or this person's practice tempo if they set one.
    private func toggleClick(_ song: Song, _ prefs: SongPrefs) {
        if metronome.isPlaying {
            metronome.stop()
            barShown = false
        } else {
            metronome.start(bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars)
            lastTick = nil; pageElapsed = 0
            // The bar shows where it is, without moving in, so a drummer's panel stays under the finger that started the click.
            barShown = true; barTouch += 1
        }
    }

    private func showBar() {
        withAnimation(PEMotion.easeOut) { barShown = true }
        barTouch += 1
    }

    /// Hides the bar 3 s after the count-in ends and after the last touch on it. With VoiceOver on it stays, so every control stays in reach.
    private func hideBarLater() async {
        guard barShown, !voiceOver else { return }
        do {
            while metronome.isPlaying, metronome.beatPosition()?.isCountIn != false { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: Self.barShowsFor)
        } catch { return }
        guard !voiceOver else { return }
        withAnimation(PEMotion.easeOut) { barShown = false }
    }

    /// The bar slides down out of the way, or fades where the person asked for less motion.
    private var barTransition: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity) }

    /// A practice tempo is personal: the team tempo stays as the leader saved it (PRD 6.1 C).
    private func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if metronome.isPlaying { metronome.bpm = clamped }
    }

    // MARK: Auto-scroll

    /// Lines per minute follow the tempo: a hymn line is about two bars (tech spec 8), paused while the person scrolls.
    private func autoScrollTick(_ date: Date, song: Song, prefs: SongPrefs) {
        defer { lastTick = date }
        guard let last = lastTick, !userScrolling, metronome.beatPosition(at: date)?.isCountIn != true else { return }
        let dt = date.timeIntervalSince(last)
        let bpm = Double(prefs.practiceBpm ?? song.bpm)
        let secondsPerLine = 60 / bpm * Double(Meter(time: song.time).beatsPerBar) * 2
        if layout.isPaged {
            let lines = max(1, layout.pages[min(page, layout.pages.count - 1)].flatMap { $0 }.reduce(0) { $0 + max($1.lines.count, 1) })
            pageElapsed += dt
            if pageElapsed >= secondsPerLine * Double(lines), page < layout.pages.count - 1 {
                pageElapsed = 0
                withAnimation(PEMotion.easeOutSlow) { page += 1 }
            }
        } else {
            let lineHeight = layout.size * (lyricsOnly(prefs) ? 1.45 : 2.85)
            let y = scrollY + lineHeight / secondsPerLine * dt
            scroll.scrollTo(y: y)
        }
    }

    // MARK: Launch state (screenshots and tests)

    private func applyLaunchState(_ song: Song, _ prefs: SongPrefs) {
        guard !appliedLaunchState, LaunchRoute.current.songID == song.id else { return }
        appliedLaunchState = true
        let state = LaunchState.current
        if state.flag("playing") == true { toggleClick(song, prefs) }
        if state.flag("focus") == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focus?.wrappedValue = true } }
        if let p = state.int("page") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { page = p } }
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

    @ViewBuilder private func sheetView(_ item: SongSheet, song: Song, prefs: SongPrefs) -> some View {
        let close = { sheet = nil }
        switch item {
        case .key:
            KeySheet(song: song, key: Binding(get: { store.prefs(song.id).key ?? song.key }, set: { k in store.update(song.id) { $0.key = k == song.key ? nil : k } }), onClose: close)
        case .capo:
            CapoSheet(key: prefs.key ?? song.key, capo: Binding(get: { store.prefs(song.id).capo }, set: { c in store.update(song.id) { $0.capo = c } }), onClose: close)
        case .display:
            // A leader opening a song from This Sunday can share this view's drawing on its lineup song, once the lineup is on the server.
            DisplaySheet(songID: song.id, key: prefs.key ?? song.key, size: Int(layout.size), largest: Int(largestSize), lyricsOnly: lyricsOnly(prefs),
                         shareLineupSongID: inLineup && store.isLeader ? store.thisSundayLineupSongID(song.id) : nil, onClose: close)
        case .listen:
            ListenSheet(song: song, onClose: close)
        case .sound:
            MetronomeSoundSheet(onClose: { close(); barTouch += 1 })
        case .chord(let name):
            ChordSheet(name: name, capo: prefs.capo, onClose: close)
        }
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
                    PEIcon(name: icon, size: 21, color: active ? PEColor.textOnAccent : PEColor.textPrimary)
                } else {
                    Text(value ?? "").font(PEFont.sans(700, 17, relativeTo: .body)).foregroundStyle(active ? PEColor.textOnAccent : PEColor.chord)
                }
                Text(label).font(PEFont.sans(600, 10, relativeTo: .caption)).foregroundStyle(active ? PEColor.textOnAccent : PEColor.textPrimary).opacity(0.85)
                    .opacity(beats == nil ? 1 : 0)
                    .overlay { if let beats { beatDots(beats) } }
            }
            // One line: where the dock has too little room, the words get smaller rather than break.
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 50)
            // A large label nearly fills its button, and a capsule's curve would leave its first and last letters off the colour.
            .background(active ? PEColor.accent : .clear, in: typeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) : AnyShape(Capsule()))
            .contentShape(Capsule())
        }
        .buttonStyle(PEPressStyle(dims: false))
        .accessibilityLabel(value.map { "\(label), \($0)" } ?? label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func beatDots(_ beats: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<beats, id: \.self) { i in
                let long = i == 0 || (group > 0 && i % group == 0)
                Capsule().fill(i == beat ? (long ? PEColor.palette("dawn-400") : PEColor.textOnAccent) : PEColor.textOnAccent.opacity(0.35))
                    .frame(width: long ? 10 : 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A drummer's tempo panel folded down while the click plays (PLS-31): the beat blocks, the tempo and stop on one row.
/// A tap on the blocks or the tempo opens the full panel.
struct DrumStrip: View {
    let bpm: Int
    var teamBpm: Int?
    let beats: Int
    var group = 0
    var beat = -1
    var onOpen: () -> Void
    var onStop: () -> Void

    var body: some View {
        HStack(spacing: PESpace.s4) {
            Button(action: onOpen) {
                HStack(spacing: PESpace.s4) {
                    PETempoBeats(beats: beats, current: beat, group: group)
                    Text("\(bpm)").font(PEFont.sans(700, 22, relativeTo: .title3)).monospacedDigit()
                        .foregroundStyle(teamBpm != nil && teamBpm != bpm ? PEColor.warningSoftText : PEColor.textPrimary)
                }
                .padding(.leading, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(PEPressStyle())
            .accessibilityLabel("Tempo panel, \(bpm) beats per minute")
            .accessibilityHint("Shows the whole tempo panel")
            Button(action: onStop) {
                PEIcon(name: "square", size: 18, color: PEColor.textOnAccent).frame(width: 44, height: 44).background(PEColor.accent, in: Circle())
            }
            .buttonStyle(PEPressStyle(scale: 0.94, dims: false)).accessibilityLabel("Stop click")
        }
        .padding(10)
        .background(PEColor.surfaceRaised, in: Capsule())
        .peShadow(.raised)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drum-strip")
    }
}

extension DynamicTypeSize {
    var uiCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}
