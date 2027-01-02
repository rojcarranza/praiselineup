import ChordKit
import Domain
import PracticeAudio
import SwiftUI

/// The song's chart with its header: the fitted pages or the scrolling chart, the drawing over it, and how it follows the click's chord
/// light and auto-scroll. Owns how the chart is laid out and where it is scrolled to.
struct SongChartPane: View {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    /// The id the song on screen goes by, which a Prev or Next changes: the chart starts over from its top.
    let currentID: String
    @Binding var sheet: SongSheet?

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.songLaunch) private var launch
    @Environment(RecordingSession.self) private var recording
    @Environment(SpotifyPlayback.self) private var playback
    @Environment(AppleMusicPlayback.self) private var appleMusic

    @State private var chartArea: CGSize = .zero
    @State private var headerHeight: CGFloat = 0
    /// What stands under the chart's last column (the progress row and Mark ready), measured as the header is: the fit keeps that room free.
    @State private var footerHeight: CGFloat = 0
    /// The width the footer was measured at, so a fit never uses a height measured at another width.
    @State private var footerMeasuredWidth: CGFloat = 0
    /// How far above a paged chart's bottom its page dots start: the room the dots take until `PageDotsProbe` reads where they stand, once the
    /// chart pages. Kept when the chart stops paging, so the fit does not flip with the probe leaving. Where no page control is found it stays.
    @State private var dotsInset: CGFloat = 30
    @State private var layout = ChartLayout(size: 18, pages: [[[]]])
    @State private var page = 0
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var scrollY: CGFloat = 0
    /// Edit chart keeps its help text in view above its bar from its opening until the person moves the chart or changes the draft (issue
    /// #845): at the largest text sizes a long title puts the help text under the bar. This holds the chart's offset when Edit chart opened,
    /// nil once the person takes over.
    @State private var helpKeptFrom: CGFloat?
    /// Where Edit chart's help text ends on the chart.
    @State private var helpBottom: CGFloat = 0
    @State private var appliedLaunchPage = false

    private static let minimumFitHeight: CGFloat = 240
    /// Above the chart, under the header: the room the paged chart's header and a scrolling chart's content leave at their top.
    private static let topPadding: CGFloat = 4
    /// Under the scrolling chart, which shows every chart that fits one page.
    private static let bottomPadding: CGFloat = 8

    private struct FitInputs: Equatable {
        var songID: String, chordPro: String, key: String, capo: Int, lyricsOnly: Bool, showNotes: Bool, diagrams: Bool, nashville: Bool, fit: Bool, size: Int?,
            columns: Int
        var area: CGSize, headerHeight: CGFloat, footerHeight: CGFloat, footerWidth: CGFloat, dotsInset: CGFloat, smallest: Int
        var typeSize: DynamicTypeSize, scale: CGFloat, wide: Bool
        var marks: [ChordMark], added: [AddedChord], editing: Bool, notes: [LineNote], ready: Bool
    }

    private var model: SongPageModel { click.model }
    private var context: SongContext { click.context }
    private var store: Store { click.store }
    private var settings: SongSettings { click.settings }
    private var edit: ChartEditSession? { model.edit }
    private var drawing: Bool { model.drawing }
    private var lit: InkAnchor? { model.lit }
    private var wide: Bool { sizeClass == .regular }
    private var margin: CGFloat { wide ? 32 : 20 }

    private func lyricsOnly(_ prefs: SongPrefs) -> Bool { context.lyricsOnly(prefs) }
    private func display(_ song: Song, _ prefs: SongPrefs, nashville: Bool = false) -> ChordDisplay { context.display(song, prefs, nashville: nashville) }
    private func numbers(_ prefs: SongPrefs) -> Bool { context.numbers(prefs) }
    private func sections(_ song: Song) -> [ChartSectionModel] { context.sections(song) }
    private func inkShown(_ prefs: SongPrefs) -> Bool { context.inkShown(prefs) }
    private func showsReady(_ song: Song) -> Bool { context.showsReady(song) }
    private var showsProgress: Bool { context.showsProgress }
    private func canEditTeam(_ song: Song) -> Bool { context.canEditTeam(song) }
    private func timedChart(_ song: Song) -> ChordProSong { context.timedChart(song) }

    private func inputs() -> FitInputs {
        FitInputs(
            songID: song.id, chordPro: edit?.song.chordPro ?? song.chordPro, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs),
            showNotes: prefs.showNotes, diagrams: prefs.showDiagrams, nashville: numbers(prefs),
            fit: prefs.fit, size: prefs.size, columns: prefs.columns, area: chartArea, headerHeight: headerHeight, footerHeight: footerHeight,
            footerWidth: footerMeasuredWidth, dotsInset: dotsInset,
            smallest: settings.smallestTextSize, typeSize: typeSize, scale: displayScale, wide: wide, marks: edit?.marks ?? store.shownMarks(for: song),
            added: edit?.added ?? store.shownAddedChords(for: song), editing: edit != nil,
            notes: edit == nil ? store.shownLineNotes(song.id) : [], ready: showsReady(song))
    }

    private func hasFooter(_ song: Song) -> Bool { showsReady(song) || showsProgress }

    /// The width the footer is measured at: the narrowest the last column can be where the fit may use the most columns the area and the
    /// person's choice allow, at the largest text size. It does not depend on the layout the fit chose, so the footer's height cannot change with
    /// the fit's own answer and send the fit back and forth between two sizes; a row that wraps only in the narrowest case leaves a little room spare.
    private var footerWidth: CGFloat {
        let width = chartArea.width - margin * 2
        let columns = prefs.columns > 0 ? prefs.columns : (width >= 900 ? 3 : 2)
        return max(ChartFitter(sections: [], display: .identity).columnWidth(ChartFitter.largestSize, count: columns, in: CGSize(width: width, height: 0)), 1)
    }

    /// The footer drawn once more, unseen, at `footerWidth` to read its height from: it is on the last page only, which the fit runs before.
    @ViewBuilder private var footerMeasure: some View {
        if hasFooter(song) {
            footerRows(song, prefs).frame(width: footerWidth, alignment: .top).fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) {
                    footerHeight = $0.height
                    footerMeasuredWidth = $0.width
                }
                .hidden()
        }
    }

    // MARK: Body

    var body: some View {
        // A GeometryReader's size is the room inside the safe area, whether the chart scrolls under the dock or is paged above it.
        GeometryReader { geo in
            VStack(spacing: 0) {
                if layout.isPaged { pagedChart(song, prefs) } else { scrollingChart(song, prefs) }
            }
            .onChange(of: geo.size, initial: true) { _, size in chartArea = size }
            // A tap on the chart holds the auto-scroll until the pill is pressed (PRD 6.3).
            .simultaneousGesture(TapGesture().onEnded { model.send(.tapped) })
        }
        .background(alignment: .topLeading) { footerMeasure }
        .onChange(of: inputs(), initial: true) { _, _ in refit(song, prefs) }
        .onChange(of: currentID) {
            page = 0
            scroll.scrollTo(edge: .top)
            model.send(.reset)
        }
        .onChange(of: lit) { _, new in followChordPage(new) }
        // Edit chart opens with its help text kept in view, until the person moves the chart or changes the draft.
        .onChange(of: edit) { old, new in
            if old == nil, new != nil { helpKeptFrom = scrollY } else if old != nil, new != nil { helpKeptFrom = nil }
        }
        .onAppear { applyLaunchPage() }
        .background {
            // A song with chord beats follows its chords instead (`followChord`), so the time-based scroll leaves it alone.
            if click.clicking && click.lightOn(prefs) && !settings.drums && model.timeline == nil {
                TimelineView(.periodic(from: .now, by: 1 / 30)) { ctx in
                    Color.clear.onChange(of: ctx.date) { _, date in autoScrollTick(date, song: song, prefs: prefs) }
                }
            }
        }
    }

    /// `page=<n>` shows that page, for tests and pictures.
    private func applyLaunchPage() {
        guard !appliedLaunchPage, launch.songID == song.id else { return }
        appliedLaunchPage = true
        if let p = launch.page { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { page = p } }
    }

    private func refit(_ song: Song, _ prefs: SongPrefs) {
        // The header's and the footer's heights arrive a frame after the area; fitting before them fitted a chart that is then fitted again.
        let footerReady = !hasFooter(song) || (footerHeight > 0 && abs(footerMeasuredWidth - footerWidth) < 0.5)
        guard chartArea.width > 0, headerHeight > 0, footerReady else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(
            sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs),
            showNotes: prefs.showNotes, credits: song.credits, traits: traits, beatsPerBar: song.beatsPerBar, displayScale: displayScale)
        let width = chartArea.width - margin * 2
        let height = chartArea.height - headerHeight - Self.topPadding - Self.bottomPadding
        let smallest = CGFloat(settings.smallestTextSize)
        // Too little room to fit anything (the drummer's panel on an iPhone): scroll at the smallest size instead of paging. The fit does the
        // same where a page would be too short for one of its lines (`shortPagesScroll`), which would run on under the page dots.
        // Editing, the chart scrolls in one column at the person's size, like a document, so every chord stays in reach.
        let editing = edit != nil
        let fit = prefs.fit && height >= Self.minimumFitHeight && !editing
        let fixed = prefs.fit && !editing ? (fit ? nil : smallest) : CGFloat(prefs.size ?? (wide ? 20 : 18))
        let area = CGSize(width: width, height: max(height, 100))
        let tail = hasFooter(song) ? footerHeight : 0
        let largest = UIDevice.current.userInterfaceIdiom == .phone ? ChartFitter.iphoneFitLimit : ChartFitter.largestSize
        let new = fitter.layout(
            in: area, smallest: smallest, columns: editing ? 1 : prefs.columns, fit: fit, fixedSize: fixed, tail: tail, pageInset: dotsInset,
            maxColumns: 3, linesStayWhole: true, largest: largest, shortPagesScroll: true)
        if new != layout {
            layout = new
            page = min(page, max(new.pages.count - 1, 0))
        }
        model.fittedSize = new.size
        model.largestSize = fitter.largestWholeSize(from: ChartFitter.largestSize, smallest: smallest, columns: prefs.columns, in: area)
    }

    /// While Edit chart keeps its help text in view, the chart stays where it opened, or just far enough down to show the help text 8 points
    /// clear of the bar, the bottom of `chartArea`. The help text and the bar take their places a frame apart as Edit chart opens, so this
    /// runs on each and may move the chart back as well as on.
    private func keepHelpInView() {
        guard let opened = helpKeptFrom, edit != nil, chartArea.height > 0 else { return }
        let offset = max(opened, helpBottom + 8 - chartArea.height)
        if abs(offset - scrollY) > 0.5 { scroll.scrollTo(y: offset) }
    }

    /// Tapped a chord: while one is on the move it goes here; otherwise the chord's menu opens.
    private func chordTapped(_ target: ChartChordTarget) {
        guard edit != nil else { return }
        model.withEdit { $0.send(.tapChord(target)) }
    }

    /// Tapped a word: a chord on the move goes here; otherwise the chord picker opens at once, with Edit the word inside it.
    private func wordTapped(_ word: ChartWordTarget) {
        guard edit != nil else { return }
        model.withEdit { $0.send(.tapWord(word)) }
    }

    /// The song's title and details, and the badges that change how it is played. Where the width allows, all on one row, so the chart
    /// gets the height; on a narrow screen the details and the badges go under the title.
    private func header(_ song: Song, _ prefs: SongPrefs) -> some View {
        let key = song.chartKey(prefs)
        let notTeam = key != song.key
        let words = store.words(ofSong: song.id)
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
                Button {
                    store.update(song.id) { $0.key = nil }
                } label: {
                    PLBadge(text: String(localized: "\(words.notGroupKey) · back to \(song.key)"), tone: .warning, icon: "undo-2")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel("\(words.notGroupKey). Back to \(song.key)")
            }
            if let other {
                // A drawing kept under a minor song's key saved as a major name ("G") was drawn on the chart in Gm, and is named so.
                let drawnIn = KeyNames.inMode(other.key, of: song.key)
                // The same key with another capo is the one other way a drawing can be out of view here.
                let drawn: (badge: String, spoken: String) =
                    drawnIn != key
                    ? (String(localized: "Drawn in \(drawnIn) · back to \(drawnIn)"), String(localized: "Drawn in \(drawnIn). Back to \(drawnIn)."))
                    : other.capo > 0
                        ? (
                            String(localized: "Drawn at capo \(other.capo) · back to capo \(other.capo)"),
                            String(localized: "Drawn at capo \(other.capo). Back to capo \(other.capo).")
                        )
                        : (String(localized: "Drawn without capo · back to no capo"), String(localized: "Drawn without capo. Back to no capo."))
                Button {
                    store.update(song.id) {
                        $0.choose(other.key, on: song)
                        $0.capo = other.capo
                    }
                } label: {
                    PLBadge(text: drawn.badge, tone: .accent, icon: "pen-tool")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel(drawn.spoken).accessibilityIdentifier("song-ink-badge")
            }
            if sharedMine {
                PLBadge(
                    text: words.isBand ? String(localized: "Shared with the band") : String(localized: "Shared with the team"), tone: .accent,
                    icon: "users"
                ).accessibilityIdentifier("song-ink-shared-badge")
            }
            ForEach(theirs, id: \.noteID) { layer in
                PLBadge(text: String(localized: "\(layer.authorFirstName)'s drawing"), tone: .accent, icon: "pen-tool").accessibilityIdentifier(
                    "song-ink-teammate-badge")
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
            // A Songbook song the person can put in their lists or take out again (PLS-923), while the Songbook switch leaves Songbook songs out.
            if edit == nil, song.starter, !store.showStarterSongs {
                let picked = store.isPicked(song.id)
                let icon = picked ? "check" : "plus"
                PLButton(title: picked ? "In my songs" : "Add to my songs", variant: picked ? .secondary : .tinted, size: .sm, icon: icon) {
                    store.togglePick(song.id)
                }
                .accessibilityIdentifier("song-my-songs")
                // Without this the label cross-fades as the button narrows, and the wider "Add to my songs" shows outside the button for a moment.
                // The title changes as the press ends, so PLPressStyle's animation of the press would animate it too; only disablesAnimations
                // keeps that inner .animation from adding it back.
                .transaction(value: picked) {
                    $0.animation = nil
                    $0.disablesAnimations = true
                }
                .padding(.bottom, 6)
            }
            // The order the song is played in (PLS-750), above the chord diagrams: it is read before the song starts, the diagrams while it plays.
            // It reads the timed chart, whose order the recording sets when the team set none, so the line names what the click plays.
            if settings.showSongOrder, edit == nil {
                let order = SongOrder.shown(timedChart(song))
                if order.count >= 2 { SongOrderStrip(order: order) { sheet = .order }.padding(.bottom, 6) }
            }
            if prefs.showDiagrams, edit == nil, !lyricsOnly {
                let shown = sections(song)
                let names = ChordDiagramStrip.names(in: shown, display: display(song, prefs))
                if !names.isEmpty { ChordDiagramStrip(names: names, sound: CapoSound(song, prefs, shown)) { sheet = .chord($0) }.padding(.bottom, 6) }
            }
            if let edit {
                VStack(alignment: .leading, spacing: 8) {
                    if canEditTeam(edit.song) {
                        PLSegmentedControl(
                            ChartEditSession.Scope.allCases.map(\.rawValue),
                            selection: Binding(
                                get: { edit.scope.rawValue },
                                set: { v in
                                    let scope = ChartEditSession.Scope(rawValue: v) ?? .me
                                    model.withEdit { $0.setSide(scope) }
                                    if let side = model.edit?.scope { settings.rememberEditScope(side) }
                                })
                        )
                        .accessibilityIdentifier("edit-scope")
                    }
                    Text(SongEditBar.hint(edit)).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("edit-hint")
                        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(Self.chartContent)).maxY }) {
                            helpBottom = $0
                            keepHelpInView()
                        }
                    if edit.scope == .all, typeSize.isAccessibilitySize { SongTeamTools(song: song, edit: edit, model: model, context: context) }
                    ChartBehindBanner(edit: edit, store: store, canSaveAsNew: model.canSaveAsNew(in: store))
                }
                .padding(.top, 6).padding(.bottom, 4)
            } else if let notice = prefs.markNotice {
                // The team changed a chord this person had marked: said once, here, until dismissed or the page is left.
                PLBanner(tone: .info, icon: "info", message: notice, onClose: { store.clearMarkNotice(song.id) })
                    .padding(.vertical, 6).accessibilityIdentifier("mark-notice")
            }
            if settings.drums, let note = song.stageNote {
                Text(note).font(PLFont.sans(500, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.note)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PLColor.noteBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.vertical, 8)
            }
            Color.clear.frame(height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { headerHeight = $0 })
    }

    private func chart(_ song: Song, _ prefs: SongPrefs, columns: [[ChartSectionModel]], credits: Bool) -> some View {
        let editing = edit.map { e in
            ChartEditing(selected: e.selected, moving: e.moving?.anchor, onChord: { chordTapped($0) }, onWord: { wordTapped($0) })
        }
        return PLChordChart(
            sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes,
            size: layout.size, columns: columns.count, columnsContent: columns, plan: layout.plan, credits: credits ? song.credits : [],
            footer: credits && (showsReady(song) || showsProgress) ? AnyView(footerRows(song, prefs)) : nil,
            onChordTap: edit == nil ? { sheet = .chord($0) } : nil,
            onNoteTap: edit == nil && prefs.showNotes && !drawing ? { sheet = .note(section: $0, line: $1) } : nil, beatsPerBar: song.beatsPerBar,
            reportsInkFrames: true, editing: editing,
            // The chord sounding lights only while the light is on: by default for a song whose chords all have timing, never for one the app only guesses.
            lit: edit == nil && click.lightOn(prefs) ? lit : nil,
            onSectionTap: click.sectionTap(song, prefs), sectionTapLabel: click.sectionTapLabeler(prefs),
            partSections: Set(model.parts.map(\.section)), onPartTap: edit == nil ? { _ = jumpToPart(of: $0) } : nil,
            isBand: store.words(ofSong: song.id).isBand
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// Under the chart's last page: the person's progress mark (PLS-975), then Mark ready for a date's song.
    private func footerRows(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            if showsProgress {
                SongProgressRow(
                    progress: prefs.progress,
                    practiceBpm: prefs.practiceBpm,
                    songBpm: song.bpm,
                    offer: prefs.shownOffer,
                    onMark: { store.setProgress($0, for: song.id) },
                    onDismissOffer: { store.dismissCanPlayOffer(for: song.id) }
                )
            }
            if showsReady(song) {
                readyRow(song)
            }
        }
    }

    private func readyRow(_ song: Song) -> some View {
        HStack {
            Spacer()
            // The chart's narrow last column proposed less than the words' width and broke "Mark ready" onto two lines. From the
            // accessibility sizes the words may still wrap, between words, so the button never goes wider than the column.
            PLReadyCheck(ready: Binding(get: { store.isReady(song.id) }, set: { store.setReady($0, for: song.id) }), large: true)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
            Spacer()
        }
        .padding(.top, 20)
    }

    /// The scrolling chart's content, where a place stays the same however far the chart is scrolled.
    private static let chartContent = "song-chart-content"

    private func scrollingChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(song, prefs)
                chart(song, prefs, columns: layout.pages.first ?? [[]], credits: true)
            }
            .padding(.horizontal, margin).padding(.top, Self.topPadding).padding(.bottom, Self.bottomPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .coordinateSpace(.named(Self.chartContent))
            .inkLayer(
                songID: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size, draws: drawing,
                editable: edit == nil,
                shown: inkShown(prefs), fingerPassesAbove: 4 + headerHeight, paletteFloats: { model.paletteFloats = $0 }
            )
            .overlayPreferenceValue(InkFramesKey.self) { frames in
                ChordFollower(frames: frames.pieces, target: lit) { followChord(at: $0) }
            }
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in scrollY = y }
        .onChange(of: chartArea.height) { keepHelpInView() }
        .onScrollPhaseChange { _, new in
            let touching = new == .interacting || new == .decelerating || new == .tracking
            model.send(.touching(touching))
            if touching { helpKeptFrom = nil }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func pagedChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            // The header takes the height it needs, so a tall one at the largest text sizes does not cut its title to one line (PREB-49). When too little is left to page the chart, refit scrolls it.
            header(song, prefs).fixedSize(horizontal: false, vertical: true).padding(.horizontal, margin).padding(.top, Self.topPadding)
            TabView(
                selection: Binding(
                    get: { page },
                    set: { new in
                        if new != page { model.send(.swiped) }
                        page = new
                    })
            ) {
                ForEach(Array(layout.pages.enumerated()), id: \.offset) { i, columns in
                    VStack(alignment: .leading, spacing: 0) {
                        chart(song, prefs, columns: columns, credits: i == layout.pages.count - 1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, margin)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .inkLayer(
                        songID: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size,
                        draws: drawing && i == page, shown: inkShown(prefs),
                        paletteFloats: { model.paletteFloats = $0 }
                    )
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .background { PageDotsProbe { if abs($0 - dotsInset) > 0.5 { dotsInset = $0 } } }
            .accessibilityLabel("Chart page \(page + 1) of \(layout.pages.count)")
        }
    }

    /// A tap on a section's name while a recording plays moves it to the first time the recording sings that section; false when it has no part.
    private func jumpToPart(of section: Int) -> Bool {
        guard let part = model.parts.first(where: { $0.section == section }) else { return false }
        switch recording.service {
        case .spotify?: playback.seek(to: part.second)
        case .appleMusic?: appleMusic.seek(to: part.second)
        case nil: return false
        }
        return true
    }

    /// The lit chord changed: the follow hears it, and answers whether the chart moves to it.
    private func followChordPage(_ anchor: InkAnchor?) {
        let target = anchor.flatMap(pageHolding)
        let move = model.send(.chord(anchor, onShownPage: target == nil || target == page))
        guard case .show = move, layout.isPaged, let target, target != page else { return }
        withAnimation(reduceMotion ? nil : PLMotion.easeOutSlow) { page = target }
    }

    /// The page of a paged chart that holds the chord's line.
    private func pageHolding(_ anchor: InkAnchor) -> Int? {
        guard layout.isPaged else { return nil }
        let holds = { (section: ChartSectionModel) in
            section.origin == anchor.section && anchor.line >= section.lineOffset && anchor.line < section.lineOffset + section.lines.count
        }
        return layout.pages.firstIndex(where: { $0.joined().contains(where: holds) })
    }

    /// The chord's line is brought into view when it falls out of the top part of the chart.
    private func followChord(at frame: CGRect) {
        guard model.follow.mode == .byChord, !layout.isPaged else { return }
        let room = max(chartArea.height - headerHeight, 200)
        guard frame.minY < scrollY + 24 || frame.maxY > scrollY + room * 0.65 else { return }
        withAnimation(reduceMotion ? nil : PLMotion.easeOutSlow) { scroll.scrollTo(y: max(frame.minY - room * 0.3, 0)) }
    }

    // MARK: Auto-scroll

    /// Lines per minute follow the tempo: a hymn line is about two bars (tech spec 8). The follow decides whether it moves: not while a hand holds the chart.
    private func autoScrollTick(_ date: Date, song: Song, prefs: SongPrefs) {
        let bpm = Double(prefs.practiceBpm ?? song.bpm)
        let secondsPerLine = 60 / bpm * Double(Meter(time: song.time).beatsPerBar) * 2
        // A scrolling chart may have no pages; only a paged chart reads its shown page.
        let shown = layout.pages.indices.contains(page) ? layout.pages[page] : layout.pages.last ?? []
        let pace = ChartFollow.Pace(
            paged: layout.isPaged, secondsPerLine: secondsPerLine, lineHeight: layout.size * (lyricsOnly(prefs) ? 1.45 : 2.85),
            pageLines: max(1, shown.flatMap { $0 }.reduce(0) { $0 + max($1.lines.count, 1) }), hasNextPage: page < layout.pages.count - 1)
        switch model.send(.tick(date, countIn: click.metronome.beatPosition(at: date)?.isCountIn == true, pace: pace)) {
        case .scroll(let by): scroll.scrollTo(y: scrollY + by)
        case .nextPage: withAnimation(PLMotion.easeOutSlow) { page += 1 }
        case .none, .show: break
        }
    }
}

/// Reports a line's frame in the chart's scrolled content when the lit chord moves to it (`SongChartPane.followChord`).
struct ChordFollower: View {
    let frames: [InkAnchor: Anchor<CGRect>]
    let target: InkAnchor?
    let onFrame: (CGRect) -> Void

    var body: some View {
        GeometryReader { geo in
            Color.clear.onChange(of: target, initial: true) { _, new in
                // A bar row reports one frame for the whole line, under its segment 0.
                if let new, let frame = frames[new] ?? frames[new.segment(0)] { onFrame(geo[frame]) }
            }
        }
        .allowsHitTesting(false)
    }
}
