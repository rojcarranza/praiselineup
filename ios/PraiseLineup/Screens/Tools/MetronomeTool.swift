import SwiftUI

/// The metronome (design ToolsScreen Metronome): This Sunday runs through the lineup at each song's tempo, your
/// practice tempo over the team's where you set one; Free is any tempo and time signature, and is where the page opens when This Sunday has no songs on this phone, or for a Just me player. This Sunday's Save for team saves
/// this Sunday's tempo for the song, as Save for team on a chart opened from This Sunday does, and leaves the song's own tempo alone.
struct MetronomeTool: View {
    @Environment(ChurchStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Held by ToolsScreen, so it lives as long as the click it describes when the segment changes and this page is rebuilt.
    @Binding var walk: MetronomeWalk
    private let metronome = MetronomeEngine.shared
    /// The click this page started: a click from the song page or stage mode is not its own.
    private var clicking: Bool { metronome.isPlaying(for: .tools) }
    private static let times = ["2/4", "3/4", "4/4", "6/8"]

    private var lineup: [Song] { store.lineup }
    /// What the click plays for each song of the lineup: the practice tempo over the team's where one is set.
    private var entries: [MetronomeWalk.Entry] {
        lineup.map { MetronomeWalk.Entry(songID: $0.id, bpm: store.prefs($0.id).practiceBpm ?? $0.bpm, time: $0.time, countInBars: $0.countInBars) }
    }
    private var song: Song? { walk.shown(in: entries).flatMap { entry in lineup.first { $0.id == entry.songID } } }
    private var position: Int? { song.flatMap { shown in lineup.firstIndex { $0.id == shown.id } } }
    private var isLineup: Bool { walk.mode == .lineup }
    private var freeBpm: Binding<Int> { Binding(get: { walk.freeBpm }, set: { move(.tempoSet($0)) }) }

    /// Every move goes through the walk, which says what the click does.
    private func move(_ event: MetronomeWalk.Event) {
        switch walk.handle(event, lineup: entries) {
        case .none: break
        case .restart: restartIfPlaying()
        case .stop: metronome.stop(for: .tools)
        }
    }

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLSegmentedControl(options: [PLOption(value: MetronomeWalk.Mode.lineup, label: "This Sunday"), PLOption(value: .free, label: "Free")],
                               selection: Binding(get: { walk.mode }, set: { move(.chose($0)) }), compact: true)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { context in
                let beat = metronome.beatPosition(at: context.date)?.beatInBar ?? -1
                if isLineup, song == nil {
                    Text("No songs on This Sunday yet. Free plays any tempo.").plText(.body, color: PLColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if isLineup, let song {
                    let prefs = store.prefs(song.id)
                    PLTempoPanel(title: song.title, feel: song.feel,
                                 bpm: Binding(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) }),
                                 teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                                 playing: clicking, beat: beat,
                                 onToggle: { toggle() }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                                 onPrev: (position ?? 0) > 0 ? { move(.previous) } : nil, onNext: (position ?? lineup.count) + 1 < lineup.count ? { move(.next) } : nil,
                                 onSaveTeam: store.tempoTarget(for: song.id, from: .thisSunday).isOffered ? { store.saveTeamTempo(prefs.practiceBpm ?? song.bpm, for: song.id, from: .thisSunday) } : nil)
                } else {
                    VStack(spacing: PLSpace.s5) {
                        PLTempoPanel(title: "Free tempo", bpm: freeBpm, time: walk.freeTime, playing: clicking, beat: beat,
                                     onToggle: { toggle() }, onTap: { if let tapped = metronome.tap() { move(.tempoSet(tapped)) } },
                                     showsPrev: false, showsNext: false)
                        PLSegmentedControl(Self.times, selection: Binding(get: { walk.freeTime }, set: { move(.timeSet($0)) }), compact: true).frame(maxWidth: 240)
                    }
                }
            }
            .padding(PLSpace.s6).background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.card)
            .onAppear { move(.opened(hasSongs: !store.isJustMe && !lineup.isEmpty)) }
            .onChange(of: walk.freeBpm) { _, now in if !isLineup, clicking || metronome.isSuspended(for: .tools) { metronome.bpm = now } }
            // A sync or a leader's edit that removes, reorders or retimes This Sunday's songs: the click follows what the panel shows.
            .onChange(of: entries, initial: true) { _, _ in move(.lineupChanged) }
            PLCard { MetronomeSoundControls() }
            if isLineup, !lineup.isEmpty {
                Text("\(store.thisSunday.longDate) · tap a song to load it").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
                PLCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(lineup.enumerated()), id: \.element.id) { k, item in
                            let current = item.id == song?.id
                            let tempo = store.prefs(item.id).practiceBpm ?? item.bpm
                            Button { move(.load(songID: item.id)) } label: {
                                // At the accessibility text sizes the tempo and time go under the title, which then has the row's width and every line it needs (PREB-42).
                                let large = typeSize.isAccessibilitySize
                                let words = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s2)) : AnyLayout(HStackLayout(spacing: PLSpace.s5))
                                HStack(alignment: large ? .firstTextBaseline : .center, spacing: PLSpace.s5) {
                                    Text("\(k + 1)").font(PLFont.font(family: .mono, weight: 500, size: 15)).foregroundStyle(current ? PLColor.accent : PLColor.textTertiary).fixedSize().frame(minWidth: 18)
                                    words {
                                        PLWholeWords(item.title).plText(current ? .headline : .body).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                        HStack(spacing: PLSpace.s5) {
                                            Text("\(tempo)").font(PLFont.sans(700, 22, relativeTo: .title2)).monospacedDigit().fixedSize()
                                                .foregroundStyle(tempo != item.bpm ? PLColor.warningSoftText : PLColor.textPrimary)
                                            Text(item.time).font(PLFont.sans(500, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).fixedSize().frame(minWidth: 30, alignment: .trailing)
                                        }
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 12).frame(minHeight: PLLayout.hitMin)
                                .background(current ? PLColor.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PLPressStyle(dims: false))
                            .accessibilityLabel("\(item.title), \(tempo) beats per minute, \(item.time)")
                            .accessibilityAddTraits(current ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }

    private func restartIfPlaying() {
        if metronome.isSuspended(for: .tools) {
            // A call stopped the click: it carries on with this song's tempo and time, not the old ones.
            if isLineup {
                if let song { metronome.retuneSuspended(for: .tools, bpm: store.prefs(song.id).practiceBpm ?? song.bpm, time: song.time) }
            } else {
                metronome.retuneSuspended(for: .tools, bpm: walk.freeBpm, time: walk.freeTime)
            }
            return
        }
        guard clicking else { return }
        metronome.stop()
        start()
    }

    private func toggle() {
        if clicking { metronome.stop(); return }
        Analytics.shared.signal(.practiceStarted(.metronome))
        move(.started)
        start()
    }

    private func start() {
        if isLineup {
            guard let song else { return }
            metronome.start(owner: .tools, bpm: store.prefs(song.id).practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars)
        } else {
            metronome.start(owner: .tools, bpm: walk.freeBpm, time: walk.freeTime, countInBars: 0)
        }
    }

    private func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        move(.tempoSet(clamped))
        if clicking || metronome.isSuspended(for: .tools) { metronome.bpm = clamped }
    }
}
