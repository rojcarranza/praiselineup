import SwiftUI
import UIKit

/// Stage mode (PRD 7.1 screen 9, design StageScreen): the lineup full screen from the store, so Wi-Fi never matters, dark
/// unless this person chose light, the screen kept awake. Taps on the right 70% go forward and on the left 30% back, pedal
/// keys do the same, and only holding "Hold to exit" leaves, so a bumped screen never does. Drummers get the locked tempo
/// panel beside the lyrics (design decisions, PRE-9).
struct StageView: View {
    let songs: [Song]
    var onExit: () -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var session: StageSession
    @State private var layout = ChartLayout(size: 22, pages: [[[]]])
    @State private var chartArea: CGSize = .zero
    @State private var holdProgress: CGFloat = 0
    @State private var adjust = false
    /// Which song the chart was last fitted for, and how long that song took to open after the tap or key that asked for it.
    @State private var fittedSongID: String?
    @State private var openMillis: Int?
    /// `-peTiming 1` shows each song's opening time as the position's accessibility value, for the stage UI tests.
    private static let showsTiming = UserDefaults.standard.bool(forKey: "peTiming")
    private let metronome = MetronomeEngine.shared

    static let holdDuration: TimeInterval = 0.9

    init(songs: [Song], start: Int = 0, onExit: @escaping () -> Void) {
        self.songs = songs
        self.onExit = onExit
        _session = State(initialValue: StageSession(count: songs.count, start: start))
    }

    private var wide: Bool { sizeClass == .regular }
    private var part: PEPart { settings.myPart }
    private var drums: Bool { part == .drums }
    private var margin: CGFloat { wide ? 32 : 20 }
    private var song: Song? { songs.indices.contains(session.index) ? songs[session.index] : nil }
    private var next: Song? { songs.indices.contains(session.index + 1) ? songs[session.index + 1] : nil }

    /// The design's stage text sizes, never under the smallest size from Settings.
    private var stageSize: CGFloat {
        let design: CGFloat = switch part { case .drums: wide ? 18 : 16; case .vocals: wide ? 28 : 25; case .chords: wide ? 24 : 22 }
        return max(design, CGFloat(settings.smallestTextSize))
    }

    var body: some View {
        let scheme = settings.stageAppearance.colorScheme
        ZStack {
            PEColor.bgApp.ignoresSafeArea()
            if let song { content(song) } else { ContentUnavailableView("No lineup yet", systemImage: "music.note.list") }
        }
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(scheme)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        // One container for the tests: on the iPad the song page under this cover has its own click bar.
        .accessibilityElement(children: .contain).accessibilityIdentifier("stage-mode")
        .background { StageKeyCatcher { _ = session.handle($0) }.allowsHitTesting(false) }
        .onAppear { session.activate() }
        .onDisappear { session.deactivate(); if metronome.isPlaying { metronome.stop() } }
        .onChange(of: session.index) { _, _ in restartClickIfPlaying() }
    }

    // MARK: Layout

    private struct FitInputs: Equatable {
        var songID: String, key: String, capo: Int, size: CGFloat, area: CGSize, columns: Int, lyricsOnly: Bool, typeSize: DynamicTypeSize
    }

    private func display(_ song: Song) -> ChordDisplay {
        let prefs = store.prefs(song.id)
        return ChordDisplay(writtenKey: song.key, key: prefs.key ?? song.key, capo: prefs.capo)
    }

    private func inputs(_ song: Song) -> FitInputs {
        let prefs = store.prefs(song.id)
        return FitInputs(songID: song.id, key: prefs.key ?? song.key, capo: prefs.capo, size: stageSize, area: chartArea,
                         columns: wide && !drums ? 2 : 1, lyricsOnly: part != .chords, typeSize: typeSize)
    }

    /// Fits upward from the stage size (PRD 6.1 C: the largest text that fits a music stand), in two columns on iPad unless
    /// drums; a song that overflows even at the stage size is paged there (assumption 7: a tap then turns the page).
    private func refit(_ song: Song) {
        guard chartArea.width > 0, chartArea.height > 0 else { return }
        let traits = UITraitCollection(preferredContentSizeCategory: typeSize.uiCategory)
        let fitter = ChartFitter(sections: song.chart.sections, display: display(song), lyricsOnly: part != .chords, showNotes: true, credits: [], traits: traits)
        var new = fitter.layout(in: chartArea, smallest: stageSize, columns: wide && !drums ? 2 : 1, fit: true)
        if new.pages.isEmpty { new = ChartLayout(size: stageSize, pages: [[[]]]) }
        if new != layout { layout = new; session.pageCount = new.pages.count }
        if fittedSongID != song.id {
            // The first song counts from the tap on Start stage mode (or from launch); the rest from the move that asked for them.
            let since = fittedSongID == nil ? (StageSession.requestedAt ?? session.movedAt) : session.movedAt
            openMillis = Int(Date().timeIntervalSince(since) * 1000)
            fittedSongID = song.id
        }
    }

    // MARK: Body

    /// With every word of the tempo panel whole, a drummer's page is taller than an iPhone's screen at the accessibility text sizes. It
    /// scrolls, so Hold to exit and the panel's buttons stay within reach, with the chart a screen high under the panel (PREB-53).
    private var drumsPageScrolls: Bool { drums && !wide && typeSize.isAccessibilitySize }

    @ViewBuilder private func content(_ song: Song) -> some View {
        if drumsPageScrolls { ScrollView { page(song) } } else { page(song) }
    }

    private func page(_ song: Song) -> some View {
        let bpm = session.tempos[song.id] ?? song.bpm
        return VStack(spacing: 0) {
            topBar
            header(song, bpm: bpm)
            if let note = song.stageNote { noteChip(note) }
            if drums && wide {
                HStack(alignment: .top, spacing: 24) {
                    drumColumn(song).frame(width: 380)
                    chart(song)
                }
                .padding(.horizontal, margin)
            } else if drums {
                VStack(spacing: 10) {
                    drumColumn(song).padding(.horizontal, 16)
                    if drumsPageScrolls {
                        chart(song).padding(.horizontal, margin).containerRelativeFrame(.vertical)
                    } else {
                        chart(song).padding(.horizontal, margin)
                    }
                }
                Color.clear.frame(height: 30)
            } else {
                chart(song).padding(.horizontal, margin)
                footer
            }
        }
        .onChange(of: inputs(song), initial: true) { _, _ in refit(song) }
    }

    /// Offline ready goes under Hold to exit where they do not fit on one line, since beside it the only way out was cut to "Hold t…" (PREB-57).
    private var topBar: some View {
        PEBesideOrUnder(spacing: 10, underSpacing: PESpace.s2) {
            holdToExit.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                PEIcon(name: "cloud-off", size: 14, color: PEColor.textSecondary)
                Text("Offline ready").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, wide ? 28 : 16).padding(.top, 4).padding(.bottom, 10)
    }

    /// Leaving takes a hold of about a second (design: 900 ms), shown as a fill across the pill; a tap does nothing.
    private var holdToExit: some View {
        Text("Hold to exit").font(PEFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PEColor.textSecondary)
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background {
                ZStack(alignment: .leading) {
                    Capsule().fill(PEColor.surfaceRaised)
                    Rectangle().fill(PEColor.accentSoft).scaleEffect(x: max(holdProgress, 0.001), anchor: .leading)
                }
                .clipShape(Capsule())
            }
            .frame(minHeight: PELayout.hitMin)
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
        let key = store.prefs(song.id).key ?? song.key
        return HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                // The overline style uppercases its text, label included: it reads "SONG 1 OF 5".
                Text("Song \(session.index + 1) of \(songs.count)").peText(.overline, color: PEColor.accent)
                    .accessibilityValue(Self.showsTiming ? String(openMillis ?? -1) + " ms" : "")
                Text(song.title).font(PEFont.display(wide ? 36 : 30, relativeTo: .title)).foregroundStyle(PEColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(drums ? "\(bpm)" : key).font(PEFont.sans(700, 28, relativeTo: .title)).monospacedDigit()
                    .foregroundStyle(drums ? PEColor.textPrimary : PEColor.chord)
                Text(drums ? "\(song.time) · key \(key)" : "\(song.time) · \(bpm)").font(PEFont.sans(500, 12, relativeTo: .caption)).foregroundStyle(PEColor.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(drums ? "\(bpm) beats per minute, \(song.time), key \(key)" : "Key \(key), \(song.time), \(bpm) beats per minute")
        }
        .padding(.horizontal, margin).padding(.top, 4).padding(.bottom, 12)
    }

    private func noteChip(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PEIcon(name: "sticky-note", size: 18, color: PEColor.note).padding(.top, 1)
            Text(note).font(PEFont.sans(600, wide ? 18 : 16, relativeTo: .body)).foregroundStyle(PEColor.note)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
        .background(PEColor.noteBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, margin).padding(.bottom, 8)
        .accessibilityElement(children: .ignore).accessibilityLabel("Stage note: \(note)")
    }

    // MARK: Chart and tap zones

    private func chart(_ song: Song) -> some View {
        GeometryReader { geo in
            let page = layout.pages.indices.contains(session.page) ? layout.pages[session.page] : [[]]
            PEChordChart(sections: song.chart.sections, display: display(song), lyricsOnly: part != .chords, showNotes: true,
                         size: layout.size, columns: max(page.count, 1), columnsContent: page, credits: [])
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
                .id("\(song.id)-\(session.page)")
                .overlay { tapZones(width: geo.size.width) }
                .onChange(of: geo.size, initial: true) { _, size in chartArea = size }
        }
        .padding(.top, 8)
    }

    /// The left 30% goes back, the right 70% forward (design StageScreen); a swipe does the same.
    private func tapZones(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            zone(.previous).frame(width: width * 0.3)
            zone(.next)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
            if drag.translation.width < -40 { session.advance() } else if drag.translation.width > 40 { session.back() }
        })
    }

    private func zone(_ move: StageSession.Move) -> some View {
        Color.clear.contentShape(Rectangle())
            .onTapGesture { switch move { case .next: session.advance(); case .previous: session.back() } }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(move == .next ? "Next" : "Previous")
            .accessibilityHint(move == .next ? "Next page or song" : "Previous page or song")
            .accessibilityIdentifier(move == .next ? "stage-next" : "stage-previous")
    }

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(songs.indices, id: \.self) { k in
                    Capsule().fill(k == session.index ? PEColor.accent : PEColor.borderStrong).frame(width: k == session.index ? 20 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            if layout.pages.count > 1 {
                Text("Page \(session.page + 1) of \(layout.pages.count)").peText(.footnote, color: PEColor.textTertiary)
            }
            Spacer(minLength: 0)
            if let next {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Next").peText(.overline, color: PEColor.textTertiary)
                    (Text("\(next.title) · ") + Text(store.prefs(next.id).key ?? next.key).foregroundStyle(PEColor.chord))
                        .font(PEFont.sans(600, 16, relativeTo: .body)).foregroundStyle(PEColor.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Last song").font(PEFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PEColor.textSecondary)
            }
        }
        .padding(.horizontal, margin).padding(.top, 14).padding(.bottom, wide ? 22 : 10)
        .overlay(alignment: .top) { Rectangle().fill(PEColor.separator).frame(height: 0.5) }
    }

    // MARK: Drummer's tempo panel

    /// Locked unless the drummer taps Adjust; tempo changes last for the session and never touch the team tempo.
    private func drumColumn(_ song: Song) -> some View {
        let bpm = Binding<Int>(get: { session.tempos[song.id] ?? song.bpm }, set: { setTempo($0, song: song) })
        return VStack(spacing: 8) {
            HStack {
                Spacer(minLength: 0)
                Button { withAnimation(PEMotion.easeOutFast) { adjust.toggle() } } label: {
                    HStack(spacing: 5) {
                        PEIcon(name: adjust ? "lock-open" : "lock", size: 13, color: adjust ? PEColor.warningSoftText : PEColor.textSecondary)
                        Text(adjust ? "Done" : "Adjust").font(PEFont.sans(600, 12, relativeTo: .caption)).foregroundStyle(adjust ? PEColor.warningSoftText : PEColor.textSecondary)
                    }
                    .padding(.horizontal, 12).frame(height: 30).background(adjust ? PEColor.warningSoft : PEColor.surfaceSunken, in: Capsule())
                    .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
                }
                .buttonStyle(PEPressStyle()).accessibilityLabel(adjust ? "Done adjusting tempo" : "Adjust tempo")
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { ctx in
                let position = metronome.beatPosition(at: ctx.date)
                PETempoPanel(feel: song.feel, bpm: bpm, teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                             playing: metronome.isPlaying, beat: position?.beatInBar ?? -1, large: wide, locked: !adjust,
                             nextLabel: next.map { "\($0.title) · \($0.bpm) · \($0.time)" } ?? "Last song",
                             onToggle: { toggleClick(song) }, onTap: { metronome.tap(); setTempo(metronome.bpm, song: song) },
                             onPrev: session.hasPrevious ? { session.go(to: session.index - 1) } : nil,
                             onNext: session.hasNext ? { session.go(to: session.index + 1) } : nil)
            }
        }
        .padding(.top, wide ? 8 : 0)
    }

    private func setTempo(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        session.tempos[song.id] = clamped == song.bpm ? nil : clamped
        if metronome.isPlaying { metronome.bpm = clamped }
    }

    private func toggleClick(_ song: Song) {
        if metronome.isPlaying {
            metronome.stop()
        } else {
            metronome.start(bpm: session.tempos[song.id] ?? song.bpm, beatsPerBar: song.beatsPerBar, countInBars: song.countInBars)
        }
    }

    /// A running click follows the next song's tempo without a count-in.
    private func restartClickIfPlaying() {
        guard metronome.isPlaying, let song else { return }
        metronome.stop()
        metronome.start(bpm: session.tempos[song.id] ?? song.bpm, beatsPerBar: song.beatsPerBar, countInBars: 0)
    }

    private func exit() {
        session.deactivate()
        if metronome.isPlaying { metronome.stop() }
        onExit()
    }
}

/// Takes the keys a Bluetooth page-turner pedal sends (tech spec 10): a UIKit responder under the stage becomes first responder
/// and hands every moving key to the session by its HID usage; the rest pass on. (SwiftUI's onKeyPress needs focus and sees
/// characters, not usages, so a pedal in a non-Latin layout or sending page keys would be missed.)
struct StageKeyCatcher: UIViewRepresentable {
    var onMove: (UIKeyboardHIDUsage) -> Void

    func makeUIView(context: Context) -> Catcher { let view = Catcher(); view.onKey = onMove; return view }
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
            if moving.isEmpty { super.pressesBegan(presses, with: event); return }
            moving.forEach { onKey?($0) }
        }
    }
}
