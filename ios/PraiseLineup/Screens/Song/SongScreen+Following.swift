import SwiftUI

/// How the chart follows the song: chord lights on the click's beat or the recording's position, and time-based auto-scroll.
extension SongScreen {
    // MARK: Click owner

    /// The click this page started and follows: a click from Tools or stage mode is not its own.
    var clickOwner: ClickOwner { .song }
    var clicking: Bool { metronome.isPlaying(for: clickOwner) }

    /// Next or Previous while this page's click plays: the click follows the new song's tempo and time with no count-in, as stage mode does,
    /// so the panel, the strip and the chord lights all read the song on screen.
    func restartClickIfPlaying(_ song: Song, _ prefs: SongPrefs) {
        guard clicking else { return }
        catchUp = ChordCatchUp()
        metronome.stop()
        metronome.start(owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: 0, band: bandArranger(song, prefs, drummer: settings.myPart == .drums))
    }

    // MARK: Chord lights

    /// Whether the chord light and the follow are on for this song (`SongPrefs.lightOn`).
    func lightOn(_ prefs: SongPrefs) -> Bool { prefs.lightOn(timed: timeline?.isTimed == true) }

    /// What the recording playing for this song says, only for its own recording version: the sing-along version does not line up with the
    /// timed lyrics of the recording. The player that plays it is the one the session names.
    func recordingState(_ song: Song) -> SpotifyPlayerState? {
        guard recording.phase(for: song.id) == .playing, recording.version(for: song.id) == .recording else { return nil }
        return recording.service == .spotify ? playback.state : appleMusic.state
    }

    /// Whether Listen's recording of this song plays, so the chart can follow it.
    func listening(_ song: Song) -> Bool { recordingState(song).map { !$0.isPaused } ?? false }

    // MARK: Song parts (PLS-786 piece 2)

    /// What the player that plays reads now, whichever phase the bar is in (a lost link keeps the bar and its state).
    private func playerState(_ song: Song) -> SpotifyPlayerState? {
        switch recording.service { case .spotify?: playback.state; case .appleMusic?: appleMusic.state; case nil: nil }
    }

    /// What the part buttons are made for: the recording's own version playing for this song (the sing-along version's seconds do not line up
    /// with the recording's lyrics), a chart as it stands, and the switch on. Nil when nothing is wanted.
    struct PartsKey: Hashable { var songID: String; var uri: String; var chart: String }
    func partsWanted(_ song: Song) -> PartsKey? {
        guard appStatus.isEnabled(SongParts.switchKey, in: store.state.account?.church?.id), recording.version(for: song.id) == .recording,
              recording.showsBar(for: song.id), let state = playerState(song) else { return nil }
        return PartsKey(songID: song.id, uri: state.uri, chart: ChordTimer.chartHash(of: song))
    }

    /// The parts of the recording that plays, from its timed lyrics; none when the lyrics are not found or match no section of the chart, so the
    /// bar keeps only its position bar. A recording already read is not asked for again when its bar returns after a lost link.
    func loadParts(_ song: Song) async {
        guard let wanted = partsWanted(song), let state = playerState(song) else { parts = []; return }
        if let kept = partsKept[wanted] { parts = kept; return }
        parts = []
        let found = LRCLib.Recording(title: state.title, artist: state.artist, duration: state.duration)
        guard let lyrics = try? await SongPartsSource.lyrics(for: found), !Task.isCancelled, partsWanted(song) == wanted else { return }
        let made = SongParts.parts(sections: song.chart.sections, beatsPerBar: song.beatsPerBar, lyrics: lyrics, order: song.chart.order)
        partsKept[wanted] = made
        parts = made
    }

    /// A tap on a section's name while a recording plays moves it to the first time the recording sings that section; false when it has no part.
    func jumpToPart(of section: Int) -> Bool {
        guard let part = parts.first(where: { $0.section == section }) else { return false }
        switch recording.service {
        case .spotify?: playback.seek(to: part.second)
        case .appleMusic?: appleMusic.seek(to: part.second)
        case nil: return false
        }
        return true
    }

    // MARK: Timing by itself (PLS-767 part 3)

    /// What this phone is asked to time for the song on screen: the library's chart (a lineup's key or tempo does not time a song twice), with the
    /// switch on. `listenClosed` makes it ask again after Listen, where the recording is picked.
    struct TimingWanted: Equatable { var songID: String; var chordPro: String; var bpm: Int; var time: String; var listenClosed: Bool }
    func timingWanted(_ song: Song) -> TimingWanted? {
        guard appStatus.isEnabled(ChordTimingMachine.switchKey, in: store.state.account?.church?.id), let master = store.song(song.id) else { return nil }
        return TimingWanted(songID: master.id, chordPro: master.chordPro, bpm: master.bpm, time: master.time, listenClosed: sheet == nil)
    }

    /// Asks the timer to time the song from the recording this device picked in Listen, else its lineup link, else the tempo service's search, ahead of any
    /// song only coming. With no recording found, nothing is asked.
    func wantTiming(_ song: Song) async {
        guard timingWanted(song) != nil, let master = store.song(song.id), let pick = await TimingPick.resolved(for: master, in: store, spotify: spotify, apple: appleMusic) else { return }
        guard !Task.isCancelled else { return }
        timer.want(master, pick: pick, priority: .shown)
    }

    /// What the phone worked out for the song's chart, for the chart as the library holds it now; nil while it is being worked out and with the switch off.
    func timingOutcome(_ song: Song) -> ChordTimer.Outcome? {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return nil }
        return timer.outcome(for: master)
    }

    /// The song's chart with the beats the phone worked out written in (never saved), which its timeline and the recording's clock read.
    func timedChart(_ song: Song) -> ChordProSong {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return song.chart }
        return ChordPro.parse(timer.timed(song.chordPro, for: master))
    }

    struct TimelineInput: Equatable { var chordPro: String; var beatsPerBar: Int; var outcome: ChordTimer.Outcome? }
    func timelineInput(_ song: Song) -> TimelineInput { TimelineInput(chordPro: song.chordPro, beatsPerBar: song.beatsPerBar, outcome: timingOutcome(song)) }

    /// What a recording's timed lyrics are fetched for: the recording that plays, on a chart whose chords all have timing, on a group with the
    /// switch on. Nil when nothing is wanted; the fetch is made again when the recording or the chart changes.
    struct ClockKey: Equatable { var songID: String; var uri: String; var chart: String; var tempo: Int; var timedTempo: Double? }
    func clockWanted(_ song: Song) -> ClockKey? {
        guard timeline?.isTimed == true, appStatus.isEnabled(ChordTimingMachine.switchKey, in: store.state.account?.church?.id),
              let state = recordingState(song) else { return nil }
        var timedTempo: Double?
        if case .timed(let timing)? = timingOutcome(song) { timedTempo = timing.tempo }
        return ClockKey(songID: song.id, uri: state.uri, chart: song.chordPro + "\(song.beatsPerBar)", tempo: song.bpm, timedTempo: timedTempo)
    }

    /// Reads the recording's timed lyrics and fits the chart's beats to its seconds. A recording with none, or that does not fit, leaves the light off while it plays.
    func loadClock(_ song: Song) async {
        clock = nil
        guard let wanted = clockWanted(song), let found = TimingPick.current(for: song.id)?.recording else { return }
        let length = recordingState(song)?.duration
        do {
            let recording = LRCLib.Recording(title: found.title, artist: found.artist, duration: found.duration ?? length)
            let lyrics = try await LRCLib.lyrics(for: recording)
            let tempo: Double
            var chart = song.chart
            if case .timed(let timing)? = timingOutcome(song) {
                // The phone timed this chart itself: the clock counts at the tempo that timing was fitted at.
                tempo = timing.tempo
                chart = timedChart(song)
            } else {
                // Beats typed into the chart win. They are counted at the recording's own tempo when the service has one; a chart far from it is not timed, so the light stays off.
                let pace = RecordingPace.choose(chart: song.bpm, recording: try? await RecordingTempo.lookup(for: recording))
                guard case .use(let bpm) = pace else { return }
                tempo = Double(bpm)
            }
            guard !Task.isCancelled, clockWanted(song) == wanted else { return }
            clock = RecordingClock(sections: chart.sections, order: chart.order, beatsPerBar: song.beatsPerBar, tempo: tempo, lyrics: lyrics)
        } catch {
            clock = nil
        }
    }

    /// What the follow task is for: it starts again when the clock or the chart changes.
    struct RecordingFollowKey: Equatable { var timeline: ChordTimeline?; var clock: RecordingClock? }

    /// What the chart follows: the click, the recording while its follow runs, or nothing. A change of source is a new start for the follow, so a
    /// hold left while the recording played does not carry over to the click.
    enum FollowSource { case click, recording }
    func followSource(_ song: Song) -> FollowSource? {
        if clicking { return .click }
        return recordingFollowKey(song).timeline != nil ? .recording : nil
    }

    func recordingFollowKey(_ song: Song) -> RecordingFollowKey {
        RecordingFollowKey(timeline: listening(song) && !clicking && clock != nil ? timeline : nil, clock: clock)
    }

    /// Lights the chord the recording is on, about 30 times a second, from the player's position; clears it when the recording stops or pauses.
    func followRecording(_ song: Song) async {
        guard let timeline, let clock, !clicking else { return }
        while !Task.isCancelled, !clicking, let state = recordingState(song), !state.isPaused {
            let beat = clock.beat(atSecond: state.position(at: Date()))
            let anchor = beat < 0 ? nil : timeline.entry(atBeat: Int(beat))?.anchor
            if lit != anchor { lit = anchor }
            try? await Task.sleep(for: .milliseconds(30))
        }
        // A click that started meanwhile owns the light now.
        if !clicking { lit = nil }
    }

    /// Lights the chord the click is on, about 30 times a second, and clears it when the click stops or counts in. A change of chord is all the chart hears.
    func followClick() async {
        guard let timeline, clicking else { lit = nil; return }
        var last: ChordTimeline.Entry?
        while !Task.isCancelled, clicking {
            let clickBeat = metronome.songBeat(for: clickOwner)
            if let clickBeat { catchUp.observe(clickBeat: clickBeat) }
            let entry = clickBeat.flatMap { timeline.entry(atBeat: catchUp.beat(atClickBeat: $0)) }
            if entry != last {
                last = entry
                lit = entry?.anchor
            }
            try? await Task.sleep(for: .milliseconds(30))
        }
        lit = nil
    }

    /// A tap on a section's name while the click plays: the light goes to that section at the next bar and counts on from there.
    func catchUpLight(to section: Int, _ song: Song) {
        guard let timeline, let beat = metronome.songBeat(for: clickOwner) else { return }
        catchUp.tap(section: section, atClickBeat: beat, in: timeline, beatsPerBar: song.beatsPerBar)
        // The chart's own tap gesture holds the follow for the same touch; a catch-up is the person asking the chart to come along, so it resumes after that.
        Task { follow.send(.resume) }
    }

    /// The lit chord changed: the follow hears it, and answers whether the chart moves to it.
    func followChordPage(_ anchor: InkAnchor?) {
        let target = anchor.flatMap(pageHolding)
        let move = follow.send(.chord(anchor, onShownPage: target == nil || target == page))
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
    func followChord(at frame: CGRect) {
        guard follow.mode == .byChord, !layout.isPaged else { return }
        let room = max(chartArea.height - headerHeight, 200)
        guard frame.minY < scrollY + 24 || frame.maxY > scrollY + room * 0.65 else { return }
        withAnimation(reduceMotion ? nil : PLMotion.easeOutSlow) { scroll.scrollTo(y: max(frame.minY - room * 0.3, 0)) }
    }

    // MARK: Auto-scroll

    /// Lines per minute follow the tempo: a hymn line is about two bars (tech spec 8). The follow decides whether it moves: not while a hand holds the chart.
    func autoScrollTick(_ date: Date, song: Song, prefs: SongPrefs) {
        let bpm = Double(prefs.practiceBpm ?? song.bpm)
        let secondsPerLine = 60 / bpm * Double(Meter(time: song.time).beatsPerBar) * 2
        // A scrolling chart may have no pages; only a paged chart reads its shown page.
        let shown = layout.pages.indices.contains(page) ? layout.pages[page] : layout.pages.last ?? []
        let pace = ChartFollow.Pace(
            paged: layout.isPaged, secondsPerLine: secondsPerLine, lineHeight: layout.size * (lyricsOnly(prefs) ? 1.45 : 2.85),
            pageLines: max(1, shown.flatMap { $0 }.reduce(0) { $0 + max($1.lines.count, 1) }), hasNextPage: page < layout.pages.count - 1)
        switch follow.send(.tick(date, countIn: metronome.beatPosition(at: date)?.isCountIn == true, pace: pace)) {
        case .scroll(let by): scroll.scrollTo(y: scrollY + by)
        case .nextPage: withAnimation(PLMotion.easeOutSlow) { page += 1 }
        case .none, .show: break
        }
    }
}

/// Reports a line's frame in the chart's scrolled content when the lit chord moves to it (`SongScreen.followChord`).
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
