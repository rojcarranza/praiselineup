import Foundation

/// Where a recording's seconds fall on a timed chart's beats (PLS-706 part 5), so the chord light can follow the recording that plays in Listen.
/// A chord that the recording's timed lyrics give a second for is an anchor (that second, that chord's start beat); between two anchors the
/// beat moves in a straight line, so a band that drifts from the song's tempo, or a chart whose beats are rounded to half bars, still keeps
/// the light within a few beats of the sound. Before the first anchor and after the last the song's tempo goes on.
struct RecordingClock: Equatable {
    struct Anchor: Equatable {
        var second: Double
        var beat: Double
    }

    /// Both values grow from one anchor to the next.
    private(set) var anchors: [Anchor]
    private let beatSeconds: Double

    /// nil when the recording's words give fewer than three chords a second, when too many of them disagree with the rest about where the
    /// first bar falls, or when the song has no tempo. `sections` are the chart's own, repeats not folded, as `ChordTiming.plan` reads them; the
    /// beats are those of the timeline the song page lights, repeats folded (`anchoredToChart`) and the play order applied (`order`), so a chord sung in a folded repeat is no anchor.
    init?(sections: [ChartSectionModel], order: [String]? = nil, beatsPerBar: Int, tempo: Double, lyrics: TimedLyrics) {
        let bar = max(beatsPerBar, 1)
        guard tempo > 0, let timeline = ChordTimeline(sections: sections.anchoredToChart.playing(in: order), beatsPerBar: bar) else { return nil }
        // The words are matched in the order the sections are first played, as `ChordTiming.plan` matches them: a chorus the order plays before
        // the verse written above it is sung there.
        let sequence = sections.firstPlayed(in: order)
        let (chartWords, wordOfChord, _) = ChordTiming.chartWords(of: sequence.map { sections[$0] }, beatsPerBar: bar)
        let secondOfWord = ChordTiming.trustedSeconds(chart: chartWords, sung: lyrics.words)
        let entryOf = ChordTiming.chordEntries(of: timeline)

        var pairs: [(entry: Int, second: Double, exact: Bool)] = []
        for (played, word) in wordOfChord {
            let anchor = InkAnchor(section: sequence[played.section], line: played.line, segment: played.segment)
            guard let entry = entryOf[anchor], let second = secondOfWord[word] else { continue }
            // A line only says when its first word starts; the words after it are spread over the line and only guessed.
            pairs.append((entry, second, lyrics.lines.contains { abs($0.start - second) < 0.001 }))
        }
        // The exact seconds alone when there are enough of them, as `ChordTiming.plan` judges its grid.
        let exactOnly = pairs.filter(\.exact)
        let used = (exactOnly.count >= 3 ? exactOnly : pairs).sorted { timeline.entries[$0.entry].start < timeline.entries[$1.entry].start }
        guard used.count >= 3 else { return nil }

        let beatSeconds = 60 / tempo
        let offsets = used.map { $0.second - Double(timeline.entries[$0.entry].start) * beatSeconds }.sorted()
        let median = offsets[offsets.count / 2]
        // The tempo of the band may differ a little from the chart's, which moves the offset along the song: allow 3% of the time on top of a bar.
        let room = beatSeconds * Double(bar) + 0.03 * (used.map(\.second).max() ?? 0)
        var kept: [Anchor] = []
        for pair in used {
            let beat = Double(timeline.entries[pair.entry].start)
            guard abs(pair.second - beat * beatSeconds - median) <= room else { continue }
            guard let last = kept.last else { kept.append(Anchor(second: pair.second, beat: beat)); continue }
            if pair.second > last.second, beat > last.beat { kept.append(Anchor(second: pair.second, beat: beat)) }
        }
        guard kept.count >= 3, kept.count * 2 >= used.count else { return nil }
        anchors = kept
        self.beatSeconds = beatSeconds
    }

    /// The song's beat (from its first bar line) at `second` of the recording; negative before the first bar.
    func beat(atSecond second: Double) -> Double {
        guard let first = anchors.first, let last = anchors.last else { return 0 }
        if second <= first.second { return first.beat + (second - first.second) / beatSeconds }
        if second >= last.second { return last.beat + (second - last.second) / beatSeconds }
        var low = 0, high = anchors.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if anchors[mid].second <= second { low = mid } else { high = mid }
        }
        let a = anchors[low], b = anchors[high]
        return a.beat + (b.beat - a.beat) * (second - a.second) / (b.second - a.second)
    }
}
