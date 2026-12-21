import ChordKit
import PracticeAudio
import SwiftUI

/// How the chart follows the song: chord lights on the click's beat, and time-based auto-scroll. A streamed recording never moves the light (PLS-786).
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
        metronome.start(
            owner: clickOwner, bpm: prefs.practiceBpm ?? song.bpm, time: song.time, countInBars: 0,
            band: bandArranger(song, prefs, drummer: settings.myPart == .drums))
    }

    // MARK: Chord lights

    /// Whether the chord light and the follow are on for this song (`SongPrefs.lightOn`).
    func lightOn(_ prefs: SongPrefs) -> Bool { prefs.lightOn(timed: timeline?.isTimed == true) }

    // MARK: Song parts (PLS-786 piece 2)

    /// What the player that plays reads now, whichever phase the bar is in (a lost link keeps the bar and its state).
    private func playerState(_ song: Song) -> SpotifyPlayerState? {
        switch recording.service {
        case .spotify?: playback.state
        case .appleMusic?: appleMusic.state
        case nil: nil
        }
    }

    /// What the part buttons are made for: the recording's own version playing for this song (the sing-along version's seconds do not line up
    /// with the recording's lyrics) from Apple Music, and a chart as it stands. Nil when nothing is wanted. A Spotify recording
    /// gets none (the captain's song_parts answer, PLS-1065): Spotify's Developer Policy (III.5) bars lyrics with its recordings, and asking
    /// LRCLIB would send Spotify's track data to another service.
    struct PartsKey: Hashable {
        var songID: String
        var uri: String
        var chart: String
    }
    func partsWanted(_ song: Song) -> PartsKey? {
        guard recording.plays(.appleMusic),
            recording.version(for: song.id) == .recording, recording.showsBar(for: song.id), let state = playerState(song)
        else { return nil }
        return PartsKey(songID: song.id, uri: state.uri, chart: ChordTimer.chartHash(of: song))
    }

    /// The parts of the recording that plays, from its timed lyrics; none when the lyrics are not found or match no section of the chart, so the
    /// bar keeps only its position bar. A recording already read is not asked for again when its bar returns after a lost link.
    func loadParts(_ song: Song) async {
        guard let wanted = partsWanted(song), let state = playerState(song) else {
            parts = []
            return
        }
        if let kept = partsKept[wanted] {
            parts = kept
            return
        }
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

    /// What this phone is asked to time for the song on screen: the library's chart (a lineup's key or tempo does not time a song twice).
    /// `listenClosed` makes it ask again after Listen, where the recording is picked.
    struct TimingWanted: Equatable {
        var songID: String
        var chordPro: String
        var bpm: Int
        var time: String
        var listenClosed: Bool
    }
    func timingWanted(_ song: Song) -> TimingWanted? {
        guard let master = store.song(song.id) else { return nil }
        return TimingWanted(songID: master.id, chordPro: master.chordPro, bpm: master.bpm, time: master.time, listenClosed: sheet == nil)
    }

    /// Asks the timer to time the song from the recording this device picked in Listen, else its lineup link, else the tempo service's search, ahead of any
    /// song only coming. With no recording found, nothing is asked.
    func wantTiming(_ song: Song) async {
        guard timingWanted(song) != nil, let master = store.song(song.id),
            let pick = await TimingPick.resolved(for: master, in: store, apple: appleMusic)
        else { return }
        guard !Task.isCancelled else { return }
        timer.want(master, pick: pick, priority: .shown)
    }

    /// What the phone worked out for the song's chart, for the chart as the library holds it now; nil while it is being worked out.
    func timingOutcome(_ song: Song) -> ChordTimer.Outcome? {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return nil }
        return timer.outcome(for: master)
    }

    /// The song's chart with the beats the phone worked out written in (never saved), which its timeline reads.
    func timedChart(_ song: Song) -> ChordProSong {
        guard timingWanted(song) != nil, let master = store.song(song.id) else { return song.chart }
        return timer.timedChart(song.chordPro, for: master)
    }

    struct TimelineInput: Equatable {
        var chordPro: String
        var beatsPerBar: Int
        var outcome: ChordTimer.Outcome?
    }
    func timelineInput(_ song: Song) -> TimelineInput { TimelineInput(chordPro: song.chordPro, beatsPerBar: song.beatsPerBar, outcome: timingOutcome(song)) }

    /// Lights the chord the click is on, about 30 times a second, and clears it when the click stops or counts in. A change of chord is all the chart hears.
    func followClick() async {
        guard let timeline, clicking else {
            lit = nil
            return
        }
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
