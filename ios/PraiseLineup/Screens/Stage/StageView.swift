import ChordKit
import Domain
import PracticeAudio
import SwiftUI
import UIKit

/// Stage mode (PRD 7.1 screen 9, design StageScreen): the lineup full screen from the store, so Wi-Fi never matters, in the app's
/// light or dark (and light theme) unless this person chose dark or light for the stage, the screen kept awake. Taps on the right 70% go forward and on the left 30% back, pedal
/// keys do the same, and only holding "Hold to exit" leaves, so a bumped screen never does. Drummers get the locked tempo
/// panel beside the lyrics (design decisions, PRE-9).
struct StageView: View {
    let songs: [Song]
    /// Where each song stands in its set when the date has several; empty otherwise.
    var places: [StagePlace] = []
    var onExit: () -> Void

    @Environment(Store.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(RecordingSession.self) private var recording
    @Environment(SpotifyPlayback.self) private var spotifyPlayback
    @Environment(AppleMusicPlayback.self) private var appleMusic
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var displayScale
    /// Where the run is in the lineup and on the page; the run that opened this view owns it and follows lineup changes.
    let session: StageSession
    /// Follow-the-leader for this run; nil plays from the phone alone.
    let follow: LeaderFollow?
    /// A passed date played alone: the top bar says Practice where it says Offline ready.
    let practice: Bool
    @State private var layout = ChartLayout(size: 22, pages: [[[]]])
    @State private var chartArea: CGSize = .zero
    /// The screen the singer's scrolling page has, where its chart sits on that page, how tall its footer is and how far it is scrolled.
    @State private var screen: CGSize = .zero
    @State private var chartFrame: CGRect = .zero
    @State private var footerHeight: CGFloat = 0
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var scrollY: CGFloat = 0
    /// How much wider the safe area's right inset is than its left, which is the iPhone Duo's strip (`rail`).
    @State private var sideInsetGap: CGFloat = 0
    @State private var holdProgress: CGFloat = 0
    @State private var adjust = false
    /// Which song the chart was last fitted for, and how long that song took to open after the tap or key that asked for it.
    @State private var fittedSongID: String?
    @State private var openMillis: Int?
    /// `-plTiming 1` shows each song's opening time as the position's accessibility value, for the stage UI tests.
    private static let showsTiming = UserDefaults.standard.bool(forKey: "plTiming")
    private let metronome = MetronomeEngine.shared
    private let pad = PadEngine.shared

    static let holdDuration: TimeInterval = 0.9

    init(songs: [Song], places: [StagePlace] = [], session: StageSession, follow: LeaderFollow? = nil, practice: Bool = false, onExit: @escaping () -> Void) {
        self.songs = songs
        self.follow = follow
        self.practice = practice
        self.places = places.count == songs.count ? places : []
        self.session = session
        self.onExit = onExit
    }

    private var wide: Bool { sizeClass == .regular }
    private var part: PLPart { settings.myPart }
    private var drums: Bool { part == .drums }
    private var margin: CGFloat { wide ? 32 : 20 }

    /// The iPhone Duo's cover display keeps a strip down its right edge, upright, for the status bar under its camera. Stage mode hides the status
    /// bar, so the page takes the strip, which would leave it a fifth of the screen short (PREB-62). The camera stays at the strip's top, in a
    /// square as wide as the strip, so the top bar keeps out of the strip and the scrolling page stops under that square. Every other screen has
    /// no strip: an iPhone on its side has the same inset on each side, and how the Duo's cover display turns could not be seen on its simulator.
    private var rail: CGFloat { verticalSizeClass == .compact ? 0 : max(sideInsetGap, 0) }

    /// Which song is on screen, and when the person last moved.
    /// A move by the person stamps `movedAt`; a lineup change that only shifts the same song's place does not, so its click and recording play on.
    private struct OnScreen: Equatable {
        var movedAt: Date
        var songID: String?
    }
    private var onScreen: OnScreen { OnScreen(movedAt: session.movedAt, songID: song?.id) }
    private var song: Song? { songs.indices.contains(session.index) ? songs[session.index] : nil }
    private var next: Song? { songs.indices.contains(session.index + 1) ? songs[session.index + 1] : nil }
    private var place: StagePlace? { places.indices.contains(session.index) ? places[session.index] : nil }
    private var nextPlace: StagePlace? { places.indices.contains(session.index + 1) ? places[session.index + 1] : nil }
    /// The next song opens another set: the band takes a break between them (design StageScreen, "After the break").
    private var nextOpensSet: StagePlace? { nextPlace.flatMap { $0.set != place?.set ? $0 : nil } }

    /// The smallest stage text is 14 pt for every part, so a song takes as few pages as possible; the fit grows it from there.
    private var stageSize: CGFloat { max(14, CGFloat(settings.smallestTextSize)) }
    /// The chart with this person's marks on it (PLS-112): a hidden chord gone, a struck one crossed out, a swapped one in its place. No editing here.
    private func sections(_ song: Song) -> [ChartSectionModel] {
        store.withLineNotes(
            AddedChords.apply(store.shownAddedChords(for: song), to: ChordMarks.apply(store.shownMarks(for: song), to: song.chart.sections, editing: false))
                .anchoredToChart, for: song)
    }
    private var maxColumns: Int { drums ? 1 : wide ? 3 : 2 }

    @Environment(\.colorScheme) private var appScheme

    var body: some View {
        let scheme = settings.stageAppearance.colorScheme(appearance: settings.appearance)
        ZStack {
            PLColor.bgApp.ignoresSafeArea()
            if let song {
                content(song).ignoresSafeArea(.container, edges: rail > 0 ? .trailing : [])
            } else {
                // A lineup can empty under a running set: the way out stays, since only the hold leaves stage mode.
                VStack(spacing: 0) {
                    holdToExit.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, wide ? 28 : 16).padding(.trailing, rail)
                    ContentUnavailableView("No setlist yet", systemImage: "music.note.list").frame(maxHeight: .infinity)
                }
            }
        }
        // Stage mode has no text field. An iPad turned after launch goes on reporting a keyboard that is not there once one has been up, which
        // squeezed the chart into the top of the screen.
        .ignoresSafeArea(.keyboard)
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.trailing - $0.safeAreaInsets.leading }) { sideInsetGap = $0 }
        .environment(\.colorScheme, scheme ?? appScheme)
        .preferredColorScheme(scheme)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        // One container for the tests: on the iPad the song page under this cover has its own click bar.
        .accessibilityElement(children: .contain).accessibilityIdentifier("stage-mode")
        .background {
            StageKeyCatcher { key in
                if StageSession.move(for: key) != .next || !scrollThroughChart() { _ = session.handle(key) }
            }
            .allowsHitTesting(false)
        }
        // Stage mode shows its own click only: a click another screen started does not carry in.
        .onAppear { if metronome.run != .stopped, !clicking, !metronome.isSuspended(for: clickOwner) { metronome.stop() } }
        .onDisappear {
            metronome.stop(for: clickOwner)
            pad.stop()
            StageActivity.shared.end()
            recording.handle(.shown(songID: nil))
        }
        // A recording belongs to the song on screen: opening stage mode on another song, or moving to one, stops it. The session decides.
        .onChange(of: song?.id, initial: true) { _, id in recording.handle(.shown(songID: id)) }
        // The Lock Screen and Dynamic Island show the song being played and the one after it: they follow exactly what they show, so a
        // swapped song in the same key or a renamed title updates them too, and a change to a song further on does not.
        .onChange(of: activityState, initial: true) { _, _ in showActivity() }
        .onChange(of: activityName) { _, _ in showActivity() }
        // A pad that is on fades across to each song's key; one in the same key plays on as it was. Every song change follows the
        // song, so a pad a call stopped comes back on the next song even in the same key; a key change on the same song follows too.
        .onChange(of: onScreen) { _, _ in
            restartClickIfPlaying()
            if let song { pad.follow(key: shownKey(song)) }
        }
        // The same song with another tempo or time: the click that is playing follows it.
        .onChange(of: song.map { "\($0.bpm)|\($0.time)|\($0.countInBars)" }) { _, _ in restartClickIfPlaying() }
        .onChange(of: song.map(shownKey)) { _, key in if let key { pad.follow(key: key) } }
        // A streamed recording never sounds mixed with the pad, which lets other apps play along (Spotify's developer policy III.7). Whichever
        // starts second wins: the pad starting quiets the recording, and the recording starting or going on again fades the pad out.
        .onChange(of: pad.isOn) { _, on in if on { recording.handle(.padStarted) } }
        .onChange(of: recordingSounds) { _, sounds in if sounds, pad.isOn { pad.stop() } }
        // Follow the leader: a leader's own turns go to the server (opening stage mode sends nothing, so a leader who comes back does not
        // move the team), a teammate's stage mode moves to the leader's song and page. The server is never needed to play; a failed call
        // changes nothing here.
        .onChange(of: session.moves) { _, _ in
            if let song { follow?.turned(LivePosition(songID: song.id, index: session.index, page: session.page)) }
        }
        .task(id: songs.map(\.id)) { await follow?.poll(session, songIDs: { songs.map(\.id) }) }
    }

    private var activityState: StageActivityAttributes.ContentState? {
        StageActivityAttributes.state(songs: songs.map { ($0.title, shownKey($0)) }, index: session.index)
    }

    private var activityName: String { store.isJustMe ? store.setlist.name : store.teamName }

    private func showActivity() {
        StageActivity.shared.show(groupName: activityName, songs: songs.map { ($0.title, shownKey($0)) }, index: session.index)
    }

    /// The key the stage shows for a song: this person's own key for it, else the song's.
    private func shownKey(_ song: Song) -> String { song.chartKey(store.prefs(song.id)) }

    // MARK: Layout

    private struct FitInputs: Equatable {
        var songID: String, key: String, capo: Int, size: CGFloat, area: CGSize, columns: Int, chosenColumns: Int, lyricsOnly: Bool, typeSize: DynamicTypeSize,
            scale: CGFloat, nashville: Bool
        var marks: [ChordMark]
        var added: [AddedChord]
    }

    private func display(_ song: Song) -> ChordDisplay {
        let prefs = store.prefs(song.id)
        return ChordDisplay(writtenKey: song.key, key: song.chartKey(prefs), capo: prefs.capo, nashville: prefs.nashville)
    }

    private func inputs(_ song: Song) -> FitInputs {
        let prefs = store.prefs(song.id)
        return FitInputs(
            songID: song.id, key: song.chartKey(prefs), capo: prefs.capo, size: stageSize, area: fitArea,
            columns: maxColumns, chosenColumns: prefs.columns, lyricsOnly: part != .chords, typeSize: typeSize, scale: displayScale,
            nashville: prefs.nashville, marks: store.shownMarks(for: song), added: store.shownAddedChords(for: song))
    }

    /// Fits upward from the stage size (PRD 6.1 C: the largest text that fits a music stand), in up to three columns on a wide screen
    /// unless drums; a song that overflows even at the stage size is paged there (assumption 7: a tap then turns the page).
    private func refit(_ song: Song) {
        guard fitArea.width > 0, fitArea.height > 0 else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(
            sections: sections(song), display: display(song), lyricsOnly: part != .chords, showNotes: true, credits: [], traits: traits,
            beatsPerBar: song.beatsPerBar,
            displayScale: displayScale)
        // A song set to 1 or 2 columns keeps them here too; Auto is the song page's rule (PLS-585).
        var new = fitter.layout(in: fitArea, smallest: stageSize, columns: store.prefs(song.id).columns, fit: true, maxColumns: maxColumns)
        if new.pages.isEmpty { new = ChartLayout(size: stageSize, pages: [[[]]]) }
        if new != layout {
            layout = new
            session.pageCount = new.pages.count
        }
        if fittedSongID != song.id {
            // The first song counts from the tap on Start stage mode (or from launch); the rest from the move that asked for them.
            let since = fittedSongID == nil ? (StageSession.requestedAt ?? session.movedAt) : session.movedAt
            openMillis = Int(Date().timeIntervalSince(since) * 1000)
            fittedSongID = song.id
        }
    }

    // MARK: Body

    /// An iPhone at the accessibility text sizes, upright or on its side, where a large one counts as wide.
    private var pageScrolls: Bool { typeSize.isAccessibilitySize && (!wide || verticalSizeClass == .compact) }

    /// With every word of the tempo panel whole, a drummer's page is taller than the screen there. It scrolls, so Hold to exit and the panel's
    /// buttons stay within reach, with the chart a screen high under the panel (PREB-53), and the title has room for every word (PREB-60). On an
    /// iPhone on its side the page is taller than the screen at every text size, so it scrolls there at the ordinary sizes too (PREB-63).
    private var drumsPageScrolls: Bool { drums && (pageScrolls || verticalSizeClass == .compact) }

    /// A singer's song details can fill the screen there, and one wrapped line of the chart can be taller than the room left. That page
    /// scrolls too, so the chart keeps above the footer and every word of the details stays (PREB-59).
    private var singerPageScrolls: Bool { !drums && pageScrolls }
    private nonisolated static let pageSpace = "stage-page"

    /// A page that scrolls, the drummer's and the singer's: one rule for both decides whether a press scrolls first (`scrollThroughChart`).
    private var pageScrollsAtAll: Bool { drumsPageScrolls || singerPageScrolls }

    @ViewBuilder private func content(_ song: Song) -> some View {
        if pageScrollsAtAll {
            ScrollView { page(song).coordinateSpace(name: Self.pageSpace) }
                .scrollBounceBehavior(.basedOnSize)
                .scrollPosition($scrollPosition)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in scrollY = y }
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { screen = $0 }
                // A new song opens at its details, and a page turned from further down a tall line opens at its top.
                .onChange(of: [session.index, session.page]) { old, new in
                    if old[0] != new[0] {
                        scrollPosition.scrollTo(edge: .top)
                    } else if scrollY > chartStop + 1 {
                        scrollPosition.scrollTo(y: chartStop)
                    }
                }
        } else {
            page(song)
        }
    }

    /// What the footer leaves of the screen where the details take under 45% of it, as on the pages that kept their lines above the footer, and
    /// the page stays still. Otherwise a whole screen, reached by scrolling, since a page turn at every line or two is harder to sing from than
    /// one scroll a song. The choice leaves out the footer: it grows with a page number, and a choice that shrank the page count would flip back.
    private var scrollingChartHeight: CGFloat {
        guard chartFrame.minY <= screen.height * 0.45 else { return screen.height - rail - Self.chartTopPadding }
        return screen.height - chartFrame.minY - footerHeight - Self.chartTopPadding
    }

    /// Where the page stops when it moves down to the chart, with the chart's first line clear of the camera.
    private var chartStop: CGFloat { max(chartFrame.minY - rail, 0) }

    private var fitArea: CGSize {
        singerPageScrolls ? CGSize(width: screen.width - margin * 2, height: scrollingChartHeight) : chartArea
    }

    /// Moves down the page while the chart page's end is under the screen, so a tap or pedal never turns past lines nobody has seen: first
    /// to the chart's top, then on by most of a screen through a line taller than it. Says whether there was anything to move to.
    private func scrollThroughChart() -> Bool {
        guard pageScrollsAtAll, chartFrame.maxY > scrollY + screen.height + 1 else { return false }
        let target = scrollY < chartStop - 1 ? chartStop : scrollY + screen.height * 0.85
        withAnimation(PLMotion.easeOutFast) { scrollPosition.scrollTo(y: min(target, chartFrame.maxY - screen.height)) }
        return true
    }

    private func forward() {
        if !scrollThroughChart() { session.advance() }
    }

    /// The click stage mode started: a click from Tools is not its own.
    private var clickOwner: ClickOwner { .stage }
    private var clicking: Bool { metronome.isPlaying(for: clickOwner) }

    /// Whether a streamed recording sounds or is about to; a paused one does not.
    private var recordingSounds: Bool {
        recording.sounds { $0 == .spotify ? spotifyPlayback.state?.isPaused : appleMusic.state?.isPaused }
    }

    private func page(_ song: Song) -> some View {
        let bpm = session.tempos[song.id] ?? song.bpm
        return VStack(spacing: 0) {
            topBar
            StageNowPlaying(song: song, inset: EdgeInsets(top: 4, leading: margin, bottom: 8, trailing: margin + rail))
            header(song, bpm: bpm)
            songOrder(song)
            if let note = song.stageNote { noteChip(note) }
            if drums && wide && !pageScrolls {
                HStack(alignment: .top, spacing: 24) {
                    drumColumn(song).frame(width: 380)
                    drumsChart(song)
                }
                .padding(.horizontal, margin)
            } else if drums {
                VStack(spacing: 10) {
                    drumColumn(song).padding(.horizontal, 16)
                    drumsChart(song).padding(.horizontal, margin)
                }
                Color.clear.frame(height: 30)
            } else if singerPageScrolls {
                growingChart(song).padding(.horizontal, margin)
                footer.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { footerHeight = $0 }
            } else {
                chart(song).padding(.horizontal, margin)
                footer
            }
        }
        .onChange(of: inputs(song), initial: true) { _, _ in refit(song) }
    }

    /// Offline ready goes under Hold to exit where they do not fit on one line, since beside it the only way out was cut to "Hold t…" (PREB-57).
    private var topBar: some View {
        PLBesideOrUnder(spacing: 10, underSpacing: PLSpace.s2) {
            holdToExit.frame(maxWidth: .infinity, alignment: .leading)
            // The pad, the recording and Offline ready wrap onto a second line where they do not fit on one, so none is cut short.
            PLFlowLayout(alignment: .center, spacing: 12, lineSpacing: 2) {
                if let song {
                    StagePadControl(key: shownKey(song))
                    StagePlayControl(song: song)
                }
                // A follow pill takes Offline ready's place while it shows, so the bar does not wrap and move the chart when a leader comes or goes.
                if let follow, follow.live {
                    followPill(follow)
                } else {
                    HStack(spacing: 6) {
                        PLIcon(name: practice ? "play" : "cloud-off", size: 14, color: PLColor.textSecondary)
                        Text(practice ? "Practice" : "Offline ready").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    }
                    // As tall as the buttons beside it, so the bar's line is as tall where this wraps onto one of its own.
                    .frame(minHeight: PLLayout.hitMin)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(practice ? "stage-practice" : "stage-offline")
                }
            }
        }
        .padding(.horizontal, wide ? 28 : 16).padding(.top, 0).padding(.bottom, 2)
        .padding(.trailing, rail)
    }

    /// A teammate who is moving with the leader says so; one who moved to another song can tap to rejoin. A leader whose turns reach the
    /// team says so too, and a leader who joined after another leader sees Lead the team beside the pill. Nothing shows until the server
    /// has answered, so a phone with no network or no leader looks as it always did.
    @ViewBuilder private func followPill(_ follow: LeaderFollow) -> some View {
        if follow.isLeadingLive {
            Text(store.words.isBand ? "Leading the band" : "Leading the team").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accent)
                .frame(minHeight: PLLayout.hitMin).accessibilityIdentifier("stage-leading")
        } else {
            if follow.following {
                Text("Following the leader").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accent)
                    .frame(minHeight: PLLayout.hitMin).accessibilityIdentifier("stage-following")
            } else {
                followButton("Rejoin the leader", id: "stage-rejoin") { follow.rejoin() }
            }
            if follow.canTakeLead {
                followButton(store.words.isBand ? "Lead the band" : "Lead the team", id: "stage-lead") {
                    follow.takeLead(session: session, songIDs: songs.map(\.id))
                }
            }
        }
    }

    private func followButton(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.accent)
                .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(scale: 1)).accessibilityIdentifier(id)
    }

    /// Leaving takes a hold of about a second (design: 900 ms), shown as a fill across the pill; a tap does nothing.
    private var holdToExit: some View {
        Text("Hold to exit").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
            .padding(.horizontal, 14).frame(minHeight: 30)
            .background {
                ZStack(alignment: .leading) {
                    Capsule().fill(PLColor.surfaceRaised)
                    Rectangle().fill(PLColor.accentSoft).scaleEffect(x: max(holdProgress, 0.001), anchor: .leading)
                }
                .clipShape(Capsule())
            }
            .frame(minHeight: PLLayout.hitMin)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: Self.holdDuration, maximumDistance: 40) {
                exit()
            } onPressingChanged: { pressing in
                withAnimation(pressing ? .linear(duration: Self.holdDuration) : .easeOut(duration: 0.15)) { holdProgress = pressing ? 1 : 0 }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Hold to exit")
            .accessibilityHint("Hold for a second to leave stage mode")
    }

    private func header(_ song: Song, bpm: Int) -> some View {
        let key = shownKey(song)
        // On a page that scrolls the key or tempo goes under the title, on one line, where the two do not fit beside each other.
        let columns = pageScrolls ? AnyLayout(PLBesideOrUnder(spacing: 12, underSpacing: 6)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
        let keyLine =
            pageScrolls ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10)) : AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
        return columns {
            VStack(alignment: .leading, spacing: 2) {
                // The overline style uppercases what it draws, but only a plain Text's label with it: this reads "SONG 1 OF 5" on every page.
                detailText(
                    (place.map { String(localized: "\($0.setName) · Song \($0.number) of \($0.count)") }
                        ?? String(localized: "Song \(session.index + 1) of \(songs.count)")).uppercased(), whole: singerPageScrolls
                ).plText(.overline, color: PLColor.accent)
                    .accessibilityValue(Self.showsTiming ? String(openMillis ?? -1) + " ms" : "")
                detailText(song.title, whole: pageScrolls).font(PLFont.display(wide ? 28 : 24, relativeTo: .title)).foregroundStyle(PLColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            keyLine {
                PLFont.sansText(drums ? "\(bpm)" : key, 700, 22, relativeTo: .title, typeSize: typeSize).monospacedDigit()
                    .foregroundStyle(drums ? PLColor.textPrimary : PLColor.chord)
                let detail = drums ? String(localized: "\(song.time) · key \(key)") : String(localized: "\(song.time) · \(bpm)")
                PLFont.sansText(detail, 500, 12, relativeTo: .caption, typeSize: typeSize).foregroundStyle(PLColor.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(drums ? "\(bpm) beats per minute, \(song.time), key \(key)" : "Key \(key), \(song.time), \(bpm) beats per minute")
        }
        .padding(.horizontal, margin).padding(.top, 0).padding(.bottom, 4)
    }

    /// A song detail: each word stays whole, with as many lines as it needs, on a page that has the room to scroll (PREB-59, PREB-60).
    @ViewBuilder private func detailText(_ text: String, whole: Bool) -> some View {
        if whole { PLWholeWords(text) } else { Text(text) }
    }

    /// The order the song is played in (PLS-750), as the song page shows it, a reminder only: a tap on the stage turns the page. The chart's
    /// room is measured under it, so the chart fits what is left.
    @ViewBuilder private func songOrder(_ song: Song) -> some View {
        let order = SongOrder.shown(song.chart)
        if settings.showSongOrder, order.count >= 2 {
            SongOrderStrip(order: order, size: wide ? 13 : 12).padding(.horizontal, margin).padding(.bottom, 8)
        }
    }

    private func noteChip(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PLIcon(name: "sticky-note", size: 18, color: PLColor.note).padding(.top, 1)
            detailText(note, whole: singerPageScrolls).font(PLFont.sans(600, wide ? 18 : 16, relativeTo: .body)).foregroundStyle(PLColor.note)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
        .background(PLColor.noteBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, margin).padding(.bottom, 8)
        .accessibilityElement(children: .ignore).accessibilityLabel("Stage note: \(note)")
    }

    // MARK: Chart and tap zones

    private static let chartTopPadding: CGFloat = 4

    private func chartPage(_ song: Song) -> some View {
        let page = layout.pages.indices.contains(session.page) ? layout.pages[session.page] : [[]]
        return PLChordChart(
            sections: sections(song), display: display(song), lyricsOnly: part != .chords, showNotes: true,
            size: layout.size, columns: max(page.count, 1), columnsContent: page, plan: layout.plan, credits: [], beatsPerBar: song.beatsPerBar,
            reportsInkFrames: true, isBand: store.words(ofSong: song.id).isBand
        )
        // Drawings show here but cannot be drawn: touches and pedals turn the page.
        .inkLayer(
            songID: song.id, key: song.chartKey(store.prefs(song.id)), capo: store.prefs(song.id).capo, lyricsOnly: part != .chords, unit: layout.size,
            draws: false, editable: false)
    }

    private func chart(_ song: Song) -> some View {
        GeometryReader { geo in
            chartPage(song)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
                .id("\(song.id)-\(session.page)")
                .overlay { tapZones(width: geo.size.width) }
                .onChange(of: geo.size, initial: true) { _, size in chartArea = size }
        }
        .padding(.top, Self.chartTopPadding)
    }

    /// The drummer's chart. A scroll view offers it no height of its own, so on the page that scrolls it is a screen high less the camera's
    /// strip (`rail`): stopped at its top under the camera (`chartStop`), its end is the screen's, and the next press turns the page.
    @ViewBuilder private func drumsChart(_ song: Song) -> some View {
        if drumsPageScrolls {
            chart(song).containerRelativeFrame(.vertical) { length, _ in length - rail }
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.pageSpace)) }, action: { chartFrame = $0 })
        } else {
            chart(song)
        }
    }

    /// The chart on the scrolling page. It takes the height of what it draws, so even a line taller than the screen pushes the footer down.
    private func growingChart(_ song: Song) -> some View {
        chartPage(song)
            .frame(maxWidth: .infinity, minHeight: max(scrollingChartHeight, 0), alignment: .topLeading)
            .clipped()
            .id("\(song.id)-\(session.page)")
            .overlay { GeometryReader { geo in tapZones(width: geo.size.width) } }
            .padding(.top, Self.chartTopPadding)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.pageSpace)) }, action: { chartFrame = $0 })
    }

    /// The left 30% goes back, the right 70% forward (design StageScreen); a swipe does the same.
    private func tapZones(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            zone(.previous).frame(width: width * 0.3)
            zone(.next)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                // On the scrolling page a finger going down the page drifts sideways too, and that is not a swipe.
                if pageScrollsAtAll && abs(drag.translation.height) > abs(drag.translation.width) { return }
                if drag.translation.width < -40 { forward() } else if drag.translation.width > 40 { session.back() }
            })
    }

    private func zone(_ move: StageSession.Move) -> some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture {
                switch move {
                case .next: forward()
                case .previous: session.back()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(move == .next ? "Next" : "Previous")
            .accessibilityHint(move == .next ? "Next page or song" : "Previous page or song")
            .accessibilityIdentifier(move == .next ? "stage-next" : "stage-previous")
    }

    @ViewBuilder private var footerContent: some View {
        if singerPageScrolls {
            // The next song goes under the page number, with every word of its name, where the two do not fit on one line.
            PLBesideOrUnder(spacing: 12, underSpacing: PLSpace.s3) {
                HStack(spacing: 12) {
                    songDots
                    pageNumber
                }.frame(maxWidth: .infinity, alignment: .leading)
                nextSong
            }
        } else {
            HStack(spacing: 12) {
                songDots
                pageNumber
                Spacer(minLength: 0)
                nextSong
            }
        }
    }

    private var footer: some View {
        footerContent
            .padding(.horizontal, margin).padding(.top, 8).padding(.bottom, wide ? 12 : 6)
            .overlay(alignment: .top) { Rectangle().fill(PLColor.separator).frame(height: 0.5) }
    }

    private var songDots: some View {
        HStack(spacing: 6) {
            ForEach(songs.indices, id: \.self) { k in
                Capsule().fill(k == session.index ? PLColor.accent : PLColor.borderStrong).frame(width: k == session.index ? 20 : 7, height: 7)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var pageNumber: some View {
        if layout.pages.count > 1 {
            Text("Page \(session.page + 1) of \(layout.pages.count)").plText(.footnote, color: PLColor.textSecondary)
        }
    }

    @ViewBuilder private var nextSong: some View {
        if let next {
            // One plain tap opens the next song at its first page from any page of this one (the tap zones turn a page at a time).
            Button {
                session.go(to: session.index + 1)
            } label: {
                VStack(alignment: singerPageScrolls ? .leading : .trailing, spacing: 2) {
                    Text(nextOpensSet.map { String(localized: "After the break · \($0.setName)") } ?? String(localized: "Next")).plText(
                        .overline, color: nextOpensSet == nil ? PLColor.textSecondary : PLColor.accent)
                    let nextKey = PLFont.sansText(next.chartKey(store.prefs(next.id)), 600, 16, relativeTo: .body, typeSize: typeSize)
                        .foregroundStyle(PLColor.chord)
                    (Text("\(next.title) · ") + nextKey + Text(" ›").foregroundStyle(PLColor.textSecondary))
                        .font(PLFont.sans(600, 16, relativeTo: .body)).foregroundStyle(PLColor.textPrimary).lineLimit(singerPageScrolls ? nil : 1)
                        .minimumScaleFactor(0.8)
                }
                .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
            }
            .buttonStyle(PLPressStyle(scale: 1))
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens this song from its first page")
            .accessibilityIdentifier("stage-next-song")
        } else {
            Text(place == nil ? "Last song" : "Last song of the last set").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(
                PLColor.textSecondary)
        }
    }

    // MARK: Drummer's tempo panel

    /// Locked unless the drummer taps Adjust; tempo changes last for the session and never touch the team tempo.
    private func drumColumn(_ song: Song) -> some View {
        let bpm = Binding<Int>(get: { session.tempos[song.id] ?? song.bpm }, set: { setTempo($0, song: song) })
        return VStack(spacing: 8) {
            HStack {
                Spacer(minLength: 0)
                Button {
                    withAnimation(PLMotion.easeOutFast) { adjust.toggle() }
                } label: {
                    HStack(spacing: 5) {
                        PLIcon(name: adjust ? "lock-open" : "lock", size: 13, color: adjust ? PLColor.warningSoftText : PLColor.textSecondary)
                        Text(adjust ? "Done" : "Adjust").font(PLFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(
                            adjust ? PLColor.warningSoftText : PLColor.textSecondary)
                    }
                    .padding(.horizontal, 12).frame(height: 30).background(adjust ? PLColor.warningSoft : PLColor.surfaceSunken, in: Capsule())
                    .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel(adjust ? "Done adjusting tempo" : "Adjust tempo")
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { ctx in
                let position = metronome.beatPosition(at: ctx.date)
                PLTempoPanel(
                    feel: song.feel, bpm: bpm, teamBpm: song.bpm, isBand: store.words(ofSong: song.id).isBand, time: song.time, subdivision: song.subdivision,
                    countIn: song.countInBars,
                    playing: clicking, beat: position?.beatInBar ?? -1, large: wide, locked: !adjust,
                    nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" } ?? String(localized: "Last song"),
                    onToggle: { toggleClick(song) }, onTap: { if let tapped = metronome.tap() { setTempo(tapped, song: song) } },
                    onPrev: session.hasPrevious ? { session.go(to: session.index - 1) } : nil,
                    onNext: session.hasNext ? { session.go(to: session.index + 1) } : nil)
            }
        }
        .padding(.top, wide ? 8 : 0)
    }

    private func setTempo(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        session.tempos[song.id] = clamped == song.bpm ? nil : clamped
        if clicking || metronome.isSuspended(for: clickOwner) { metronome.bpm = clamped }
    }

    private func toggleClick(_ song: Song) {
        if clicking {
            metronome.stop()
        } else {
            metronome.start(owner: .stage, bpm: session.tempos[song.id] ?? song.bpm, time: song.time, countInBars: song.countInBars, sound: .click)
        }
    }

    /// A running click follows the next song's tempo without a count-in.
    private func restartClickIfPlaying() {
        guard let song else { return }
        guard clicking else {
            metronome.retuneSuspended(for: clickOwner, bpm: session.tempos[song.id] ?? song.bpm, time: song.time)
            return
        }
        metronome.stop()
        metronome.start(owner: .stage, bpm: session.tempos[song.id] ?? song.bpm, time: song.time, countInBars: 0, sound: .click)
    }

    private func exit() {
        metronome.stop(for: clickOwner)
        pad.stop()
        onExit()
    }
}

/// Takes the keys a Bluetooth page-turner pedal sends (tech spec 10): a UIKit responder under the stage becomes first responder
/// and hands every moving key to the session by its HID usage; the rest pass on. (SwiftUI's onKeyPress needs focus and sees
/// characters, not usages, so a pedal in a non-Latin layout or sending page keys would be missed.)
struct StageKeyCatcher: UIViewRepresentable {
    var onMove: (UIKeyboardHIDUsage) -> Void

    func makeUIView(context: Context) -> Catcher {
        let view = Catcher()
        view.onKey = onMove
        return view
    }
    func updateUIView(_ view: Catcher, context: Context) { view.onKey = onMove }

    final class Catcher: UIView {
        var onKey: ((UIKeyboardHIDUsage) -> Void)?
        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { DispatchQueue.main.async { self.becomeFirstResponder() } }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let moving = presses.compactMap { $0.key?.keyCode }.filter { StageSession.move(for: $0) != nil }
            if moving.isEmpty {
                super.pressesBegan(presses, with: event)
                return
            }
            for key in moving { onKey?(key) }
        }
    }
}
