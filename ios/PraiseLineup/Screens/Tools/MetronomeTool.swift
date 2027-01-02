import Domain
import PracticeAudio
import SwiftUI

/// The metronome (design ToolsScreen Metronome): Lineup runs through a date's songs at each song's tempo, your practice tempo over the
/// team's where you set one. The date is the next one until Change picks another, an earlier date included, which plays its own songs,
/// tempos, times and count-ins and offers no Save for team. A Just me player has no dates: Lineup plays their setlist, as Start stage mode
/// does, never the sample church's. Free is any tempo and time signature, and is where the page opens when the next date has no songs on
/// this phone, or for a Just me player. Save for team on a coming date saves that date's tempo for the song, as Save for team on a chart
/// opened from it does, and leaves the song's own tempo alone.
struct MetronomeTool: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Held by the shell, so it outlives this page when the segment changes or the person leaves Tools.
    @Binding var walk: MetronomeWalk
    private let metronome = MetronomeEngine.shared
    /// The click this page started: a click from the song page or stage mode is not its own.
    private var clicking: Bool { metronome.isPlaying(for: .tools) }
    private static let times = ["2/4", "3/4", "4/4", "6/8"]

    @State private var choosing = false
    /// The date whose lineup plays: the one picked, or the next date when none was or the picked one left this group's schedule.
    private var viewedID: String {
        if let id = walk.dateID, let date = Self.service(in: store.lookup(id)) { return date.id }
        return store.nextDate.id
    }
    private var viewed: GroupDate { Self.service(in: store.lookup(viewedID)) ?? store.nextDate }
    private var isPast: Bool { if case .ended = store.lookup(viewedID) { true } else { false } }
    private static func service(in lookup: DateLookup) -> GroupDate? {
        switch lookup {
        case .here(let service), .ended(let service): service
        default: nil
        }
    }
    /// The songs Start stage mode would play for this date, so a Just me player hears their setlist and never the sample church's lineup.
    private var lineup: [Song] { store.stageSongs(on: viewedID) }
    /// A Just me player's setlist has no tempos of its own, so Save for team writes where it does on their chart from the Library.
    private var tempoPlace: TempoPlace { store.isJustMe ? .library : .date(viewedID) }
    /// What the click plays for each song of a date's lineup: the practice tempo over the date's or the team's where one is set.
    private func entries(of songs: [Song]) -> [MetronomeWalk.Entry] {
        songs.map { MetronomeWalk.Entry(songID: $0.id, bpm: store.prefs($0.id).practiceBpm ?? $0.bpm, time: $0.time, countInBars: $0.countInBars) }
    }
    private var entries: [MetronomeWalk.Entry] { entries(of: lineup) }
    private var song: Song? { walk.shown(in: entries).flatMap { entry in lineup.first { $0.id == entry.songID } } }
    private var position: Int? { song.flatMap { shown in lineup.firstIndex { $0.id == shown.id } } }
    private var isLineup: Bool { walk.mode == .lineup }
    private var freeBpm: Binding<Int> { Binding(get: { walk.freeBpm }, set: { move(.tempoSet($0)) }) }

    /// Every move goes through the walk, which says what the click does.
    private func move(_ event: MetronomeWalk.Event, lineup: [MetronomeWalk.Entry]? = nil) {
        switch walk.handle(event, lineup: lineup ?? entries) {
        case .none: break
        case .restart: restartIfPlaying()
        case .stop: metronome.stop(for: .tools)
        }
    }

    var body: some View {
        VStack(spacing: PLSpace.s5) {
            PLSegmentedControl(
                options: [PLOption(value: MetronomeWalk.Mode.lineup, label: "Lineup"), PLOption(value: .free, label: "Free")],
                selection: Binding(get: { walk.mode }, set: { move(.chose($0)) }), compact: true)
            if isLineup, store.isJustMe {
                if !lineup.isEmpty { MetronomeSetlistRow() }
            } else if isLineup {
                MetronomeDateRow(service: viewed, past: isPast, onChange: store.groups.isEmpty ? nil : { choosing = true })
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !clicking)) { context in
                let beat = metronome.beatPosition(at: context.date)?.beatInBar ?? -1
                if isLineup, song == nil {
                    Text(
                        store.isJustMe
                            ? "No songs in your setlist yet. Free plays any tempo."
                            : isPast
                                ? "No songs on this date on this \(plDeviceWord). Free plays any tempo."
                                : "No songs on the next date yet. Free plays any tempo."
                    )
                    .plText(.body, color: PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if isLineup, let song {
                    let prefs = store.prefs(song.id)
                    PLTempoPanel(
                        title: song.title, feel: song.feel,
                        bpm: Binding(get: { prefs.practiceBpm ?? song.bpm }, set: { setPractice($0, song: song) }),
                        teamBpm: song.bpm, isBand: store.words(ofSong: song.id).isBand, time: song.time, subdivision: song.subdivision,
                        countIn: song.countInBars,
                        playing: clicking, beat: beat,
                        onToggle: { toggle() }, onTap: { if let tapped = metronome.tap() { setPractice(tapped, song: song) } },
                        onPrev: (position ?? 0) > 0 ? { move(.previous) } : nil, onNext: (position ?? lineup.count) + 1 < lineup.count ? { move(.next) } : nil,
                        onSaveTeam: store.tempoTarget(for: song.id, from: tempoPlace).isOffered
                            ? { store.saveTeamTempo(prefs.practiceBpm ?? song.bpm, for: song.id, from: tempoPlace) } : nil)
                } else {
                    VStack(spacing: PLSpace.s5) {
                        PLTempoPanel(
                            title: "Free tempo", bpm: freeBpm, time: walk.freeTime, playing: clicking, beat: beat,
                            onToggle: { toggle() }, onTap: { if let tapped = metronome.tap() { move(.tempoSet(tapped)) } },
                            showsPrev: false, showsNext: false)
                        PLSegmentedControl(Self.times, selection: Binding(get: { walk.freeTime }, set: { move(.timeSet($0)) }), compact: true).frame(
                            maxWidth: 240)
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
                Text("Tap a song to load it").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PLSpace.s3)
                PLCard(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(Array(lineup.enumerated()), id: \.element.id) { k, item in
                            let current = item.id == song?.id
                            let tempo = store.prefs(item.id).practiceBpm ?? item.bpm
                            Button {
                                move(.load(songID: item.id))
                            } label: {
                                // At the accessibility text sizes the tempo and time go under the title, which then has the row's width and every line it needs (PREB-42).
                                let large = typeSize.isAccessibilitySize
                                let words =
                                    large ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s2)) : AnyLayout(HStackLayout(spacing: PLSpace.s5))
                                HStack(alignment: large ? .firstTextBaseline : .center, spacing: PLSpace.s5) {
                                    Text("\(k + 1)").font(PLFont.font(family: .mono, weight: 500, size: 15)).foregroundStyle(
                                        current ? PLColor.accent : PLColor.textTertiary
                                    ).fixedSize().frame(minWidth: 18)
                                    words {
                                        PLWholeWords(item.title).plText(current ? .headline : .body).lineLimit(1).frame(
                                            maxWidth: .infinity, alignment: .leading)
                                        HStack(spacing: PLSpace.s5) {
                                            Text("\(tempo)").font(PLFont.sans(700, 22, relativeTo: .title2)).monospacedDigit().fixedSize()
                                                .foregroundStyle(tempo != item.bpm ? PLColor.warningSoftText : PLColor.textPrimary)
                                            Text(item.time).font(PLFont.sans(500, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary).fixedSize()
                                                .frame(minWidth: 30, alignment: .trailing)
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
        .plSheet(isPresented: $choosing, detent: .large) {
            MetronomeLineupChooser(current: viewedID, onPick: pick, onClose: { choosing = false })
        }
    }

    /// A date of another group opens that group and fetches its news, as Home does. The date already shown and held changes
    /// nothing; any other date loads its first song. A group's next date, once its group is open, becomes the next date again (nil),
    /// so it follows the schedule.
    private func pick(_ date: LineupDate) {
        choosing = false
        let id = date.date.id
        if date.group.isOpen {
            let held = id == store.nextDate.id ? nil : id
            guard !(id == viewedID && walk.dateID == held) else { return }
        } else {
            store.open(group: date.group.id)
            Task { await account.refresh() }
        }
        move(.dateChosen(id == store.nextDate.id ? nil : id), lineup: entries(of: store.lineupSongs(for: id)))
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
        if clicking {
            metronome.stop()
            return
        }
        store.countPracticeStart(.metronome)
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
