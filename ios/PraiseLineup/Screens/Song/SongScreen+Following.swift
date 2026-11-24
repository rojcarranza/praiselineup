import SwiftUI

/// How the chart follows the song: chord lights on the beat, and time-based auto-scroll.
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
