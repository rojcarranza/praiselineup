import SwiftUI

/// How the chart follows the song: chord lights on the beat, and time-based auto-scroll.
extension SongScreen {
    // MARK: Click owner

    /// The click this page started and follows: a click from Tools or stage mode is not its own.
    var clickOwner: ClickOwner { .song }
    var clicking: Bool { metronome.isPlaying(for: clickOwner) }

    // MARK: Chord lights

    /// Lights the chord the click is on, about 30 times a second, and clears it when the click stops or counts in. A change of chord is all the chart hears.
    func followClick() async {
        guard let timeline, clicking else { lit = nil; return }
        var last: ChordTimeline.Entry?
        while !Task.isCancelled, clicking {
            let entry = metronome.songBeat(for: clickOwner).flatMap { timeline.entry(atBeat: $0) }
            if entry != last {
                last = entry
                lit = entry?.anchor
            }
            try? await Task.sleep(for: .milliseconds(30))
        }
        lit = nil
    }

    /// The chord's line is brought into view when it falls out of the top part of the chart.
    func followChord(at frame: CGRect) {
        guard !userScrolling, !layout.isPaged else { return }
        let room = max(chartArea.height - headerHeight, 200)
        guard frame.minY < scrollY + 24 || frame.maxY > scrollY + room * 0.65 else { return }
        withAnimation(reduceMotion ? nil : PLMotion.easeOutSlow) { scroll.scrollTo(y: max(frame.minY - room * 0.3, 0)) }
    }

    /// A paged chart turns to the page holding the lit chord's line.
    func showPage(of anchor: InkAnchor) {
        guard layout.isPaged, !userScrolling else { return }
        let holds = { (section: ChartSectionModel) in
            section.origin == anchor.section && anchor.line >= section.lineOffset && anchor.line < section.lineOffset + section.lines.count
        }
        guard let target = layout.pages.firstIndex(where: { $0.joined().contains(where: holds) }), target != page else { return }
        withAnimation(reduceMotion ? nil : PLMotion.easeOutSlow) { page = target }
    }

    // MARK: Auto-scroll

    /// Lines per minute follow the tempo: a hymn line is about two bars (tech spec 8), paused while the person scrolls.
    func autoScrollTick(_ date: Date, song: Song, prefs: SongPrefs) {
        defer { lastTick = date }
        guard let last = lastTick, !userScrolling, metronome.beatPosition(at: date)?.isCountIn != true else { return }
        let dt = date.timeIntervalSince(last)
        let bpm = Double(prefs.practiceBpm ?? song.bpm)
        let secondsPerLine = 60 / bpm * Double(Meter(time: song.time).beatsPerBar) * 2
        if layout.isPaged {
            let lines = max(1, layout.pages[min(page, layout.pages.count - 1)].flatMap { $0 }.reduce(0) { $0 + max($1.lines.count, 1) })
            pageElapsed += dt
            if pageElapsed >= secondsPerLine * Double(lines), page < layout.pages.count - 1 {
                pageElapsed = 0
                withAnimation(PLMotion.easeOutSlow) { page += 1 }
            }
        } else {
            let lineHeight = layout.size * (lyricsOnly(prefs) ? 1.45 : 2.85)
            let y = scrollY + lineHeight / secondsPerLine * dt
            scroll.scrollTo(y: y)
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
