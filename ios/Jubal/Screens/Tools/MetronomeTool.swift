import SwiftUI

/// The metronome (design ToolsScreen Metronome): This Sunday runs through the lineup at each song's tempo, your
/// practice tempo over the team's where you set one; Free is any tempo and time signature.
struct MetronomeTool: View {
    @Environment(ChurchStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var mode = "This Sunday"
    @State private var index = 0
    @State private var freeBpm = 72
    @State private var freeTime = "4/4"
    private let metronome = MetronomeEngine.shared
    private static let times = ["2/4", "3/4", "4/4", "6/8"]

    private var lineup: [Song] { store.lineup }
    private var song: Song? { lineup.indices.contains(index) ? lineup[index] : lineup.first }
    private var isLineup: Bool { mode == "This Sunday" }

    var body: some View {
        VStack(spacing: JBSpace.s5) {
            JBSegmentedControl(["This Sunday", "Free"], selection: $mode, compact: true)
                .onChange(of: mode) { _, _ in restartIfPlaying() }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !metronome.isPlaying)) { context in
                let beat = metronome.beatPosition(at: context.date)?.beatInBar ?? -1
                if isLineup, let song {
                    let prefs = store.prefs(song.id)
                    JBTempoPanel(title: song.title, feel: song.feel,
                                 bpm: Binding(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) }),
                                 teamBpm: song.bpm, time: song.time, subdivision: song.subdivision, countIn: song.countInBars,
                                 playing: metronome.isPlaying, beat: beat,
                                 onToggle: { toggle() }, onTap: { metronome.tap(); setPractice(metronome.bpm, song: song) },
                                 onPrev: index > 0 ? { load(index - 1) } : nil, onNext: index + 1 < lineup.count ? { load(index + 1) } : nil,
                                 onSaveTeam: store.isLeader ? { store.setTeamBpm(prefs.practiceBpm ?? song.bpm, for: song.id) } : nil)
                } else {
                    VStack(spacing: JBSpace.s5) {
                        JBTempoPanel(title: "Free tempo", bpm: $freeBpm, time: freeTime, playing: metronome.isPlaying, beat: beat,
                                     onToggle: { toggle() }, onTap: { metronome.tap(); freeBpm = metronome.bpm },
                                     showsPrev: false, showsNext: false)
                        JBSegmentedControl(Self.times, selection: $freeTime, compact: true).frame(maxWidth: 240)
                            .onChange(of: freeTime) { _, _ in restartIfPlaying() }
                    }
                }
            }
            .padding(JBSpace.s6).background(JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous)).peShadow(.card)
            .onChange(of: freeBpm) { _, now in if !isLineup, metronome.isPlaying { metronome.bpm = now } }
            JBCard { MetronomeSoundControls() }
            if isLineup {
                Text("\(store.thisSunday.longDate) · tap a song to load it").font(JBFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(JBColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, JBSpace.s3)
                JBCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(lineup.enumerated()), id: \.element.id) { k, item in
                            let current = k == index
                            let tempo = store.prefs(item.id).practiceBpm ?? item.bpm
                            Button { load(k) } label: {
                                // At the accessibility text sizes the tempo and time go under the title, which then has the row's width and every line it needs (PREB-42).
                                let large = typeSize.isAccessibilitySize
                                let words = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: JBSpace.s2)) : AnyLayout(HStackLayout(spacing: JBSpace.s5))
                                HStack(alignment: large ? .firstTextBaseline : .center, spacing: JBSpace.s5) {
                                    Text("\(k + 1)").font(JBFont.font(family: .mono, weight: 500, size: 15)).foregroundStyle(current ? JBColor.accent : JBColor.textTertiary).fixedSize().frame(minWidth: 18)
                                    words {
                                        JBWholeWords(item.title).peText(current ? .headline : .body).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                        HStack(spacing: JBSpace.s5) {
                                            Text("\(tempo)").font(JBFont.sans(700, 22, relativeTo: .title2)).monospacedDigit().fixedSize()
                                                .foregroundStyle(tempo != item.bpm ? JBColor.warningSoftText : JBColor.textPrimary)
                                            Text(item.time).font(JBFont.sans(500, 13, relativeTo: .footnote)).foregroundStyle(JBColor.textSecondary).fixedSize().frame(minWidth: 30, alignment: .trailing)
                                        }
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 12).frame(minHeight: JBLayout.hitMin)
                                .background(current ? JBColor.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(JBPressStyle(dims: false))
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
        guard metronome.isPlaying else { return }
        metronome.stop()
        start()
    }

    private func toggle() { metronome.isPlaying ? metronome.stop() : start() }

    private func start() {
        if isLineup, let song {
            metronome.start(bpm: store.prefs(song.id).practiceBpm ?? song.bpm, time: song.time, countInBars: song.countInBars)
        } else {
            metronome.start(bpm: freeBpm, time: freeTime, countInBars: 0)
        }
    }

    private func setPractice(_ bpm: Int, song: Song) {
        let clamped = MetronomeEngine.clamp(bpm: bpm)
        store.update(song.id) { $0.practiceBpm = clamped == song.bpm ? nil : clamped }
        if metronome.isPlaying { metronome.bpm = clamped }
    }
}
