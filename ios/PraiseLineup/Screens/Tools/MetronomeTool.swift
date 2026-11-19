import SwiftUI

/// The metronome (design ToolsScreen Metronome): This Sunday runs through the lineup at each song's tempo, your
/// practice tempo over the team's where you set one; Free is any tempo and time signature. This Sunday's Save for team saves
/// this Sunday's tempo for the song, as Save for team on a chart opened from This Sunday does, and leaves the song's own tempo alone.
struct MetronomeTool: View {
    @Environment(ChurchStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var mode = "This Sunday"
    @State private var index = 0
    @State private var freeBpm = 72
    @State private var freeTime = "4/4"
    private let metronome = MetronomeEngine.shared
    /// The click this page started: a click from the song page or stage mode is not its own.
    private var clicking: Bool { metronome.isPlaying(for: .tools) }
    private static let times = ["2/4", "3/4", "4/4", "6/8"]

    private var lineup: [Song] { store.lineup }
    private var song: Song? { lineup.indices.contains(index) ? lineup[index] : lineup.first }
    private var isLineup: Bool { mode == "This Sunday" }

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLSegmentedControl(["This Sunday", "Free"], selection: $mode, compact: true)
                .onChange(of: mode) { _, _ in restartIfPlaying() }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { context in
                let beat = metronome.beatPosition(at: context.date)?.beatInBar ?? -1
                if isLineup, let song {
                    let prefs = store.prefs(song.id)
                    PLTempoPanel(title: song.title, feel: song.feel,
                                 bpm: Binding(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) }),
                                 teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                                 playing: clicking, beat: beat,
                                 onToggle: { toggle() }, onTap: { metronome.tap(); setPractice(metronome.bpm, song: song) },
                                 onPrev: index > 0 ? { load(index - 1) } : nil, onNext: index + 1 < lineup.count ? { load(index + 1) } : nil,
                                 onSaveTeam: { store.setLineupBpm(prefs.practiceBpm ?? song.bpm, for: song.id) })
                } else {
                    VStack(spacing: PLSpace.s5) {
                        PLTempoPanel(title: "Free tempo", bpm: $freeBpm, time: freeTime, playing: clicking, beat: beat,
                                     onToggle: { toggle() }, onTap: { metronome.tap(); freeBpm = metronome.bpm },
                                     showsPrev: false, showsNext: false)
                        PLSegmentedControl(Self.times, selection: $freeTime, compact: true).frame(maxWidth: 240)
                            .onChange(of: freeTime) { _, _ in restartIfPlaying() }
                    }
                }
            }
            .padding(PLSpace.s6).background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.card)
            .onChange(of: freeBpm) { _, now in if !isLineup, clicking || metronome.isSuspended(for: .tools) { metronome.bpm = now } }
            PLCard { MetronomeSoundControls() }
            if isLineup {
                Text("\(store.thisSunday.longDate) · tap a song to load it").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
                PLCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(lineup.enumerated()), id: \.element.id) { k, item in
                            let current = k == index
                            let tempo = store.prefs(item.id).practiceBpm ?? item.bpm
                            Button { load(k) } label: {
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

    private func load(_ k: Int) {
        index = k
        restartIfPlaying()
    }

    private func restartIfPlaying() {
        if metronome.isSuspended(for: .tools) {
            // A call stopped the click: it carries on with this song's tempo and time, not the old ones.
            if isLineup, let song {
                metronome.retuneSuspended(for: .tools, bpm: store.prefs(song.id).practiceBpm ?? song.bpm, time: song.time)
            } else {
                metronome.retuneSuspended(for: .tools, bpm: freeBpm, time: freeTime)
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
        start()
    }

    private func start() {
        if isLineup, let song {
            metronome.start(owner: .tools, bpm: store.prefs(song.id).practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars)
        } else {
            metronome.start(owner: .tools, bpm: freeBpm, time: freeTime, countInBars: 0)
        }
    }

    private func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if clicking || metronome.isSuspended(for: .tools) { metronome.bpm = clamped }
    }
}
