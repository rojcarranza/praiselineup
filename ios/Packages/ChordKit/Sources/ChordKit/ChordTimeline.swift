import Foundation

/// Where each chord of a chart falls in time (PRD 6.3, Q16): the beats every chord is played, in the order the song is played. The click's beat
/// count looks up the chord sounding, which the chart then lights.
///
/// The beats come from what the song editor saved with the chart (`{x_beats: 4 2 2}` under a line, `ChartLineModel.beats`) and from bar rows
/// ("| C / / / |", whose held beats are known; a bar with fewer chords than beats shares the bar between them, the last taking what is left). A chord line with neither
/// is guessed from its words, a beat a syllable scaled to whole or half bars (`BeatGuess`); a sung line with no chord adds its length to the chord before it, or after a repeat plays as a stretch with no chord. A song with no chord has no timeline, so nothing lights for it.
public struct ChordTimeline: Equatable, Sendable {
    /// One chord, or one stretch of the song with no chord to light (a section that plays again).
    public struct Entry: Equatable, Sendable {
        /// The chord on the chart: its line, and its segment (a bar row's segment is the chord's number in the row). nil for a repeat.
        public var anchor: InkAnchor?
        /// The beat, from the first beat after the count-in, where it starts.
        public var start: Int
        public var beats: Int
        public var end: Int { start + beats }
        /// The chord as written, in the song's own key; nil for a repeat and for a stretch before the first chord. The band plays it (`BandArranger`).
        public var chord: String?
        /// A repeated section: where the stretch it plays again starts and how long that is, in song beats. nil for any other entry.
        var replays: Replay?
        /// This entry opens a new section of the song.
        public var opensSection = false

        public struct Replay: Equatable, Sendable {
            public var from: Int
            public var length: Int
        }
    }

    /// One chord of the song as it is played, repeats written out: where it starts, how many beats it holds and whether a new section opens with it.
    public struct Played: Equatable, Sendable {
        public var chord: String?
        public var start: Int
        public var beats: Int
        public var opensSection: Bool

        public init(chord: String? = nil, start: Int, beats: Int, opensSection: Bool) {
            self.chord = chord
            self.start = start
            self.beats = beats
            self.opensSection = opensSection
        }
    }

    public private(set) var entries: [Entry] = []
    /// Where each section the chart draws once begins, in song beats, by its `origin`; a section with no chord or held line has none.
    private(set) var sectionStarts: [Int: Int] = [:]
    /// Whether the chart holds beats for at least three in four of its chord lines (typed or timed from a recording, or a bar row), the rest being
    /// guessed from their words (`BeatGuess`): only then does the light match how the song is played, so only then is it on by default (PLS-706
    /// part 5). Timing from a recording leaves the last chord it times, and any line the recording does not reach, guessed, so "every line" would never hold.
    public var isTimed: Bool { chordLines > 0 && guessedLines * 4 <= chordLines }
    private var chordLines = 0
    private var guessedLines = 0
    /// The beats of the whole song.
    var totalBeats: Int { entries.last?.end ?? 0 }

    /// The timeline of `sections` as the chart draws them: repeats folded and `origin` set (`anchoredToChart`), so the anchors are the chart's own.
    /// nil when the chart has no chord.
    public init?(sections: [ChartSectionModel], beatsPerBar: Int) {
        let bar = max(beatsPerBar, 1)
        var length: [String: Int] = [:]
        var starts: [String: Int] = [:]
        var start = 0
        for section in sections {
            if section.repeatOf != nil {
                let target = section.repeatTarget.flatMap { length[$0] } ?? 0
                let beats = target * (section.repeatCount ?? 1)
                if beats > 0 {
                    let source = section.repeatTarget.flatMap { starts[$0] } ?? 0
                    entries.append(Entry(anchor: nil, start: start, beats: beats, replays: Entry.Replay(from: source, length: target), opensSection: true))
                    start += beats
                }
                continue
            }
            let first = start
            let firstEntry = entries.count
            for (i, line) in section.lines.enumerated() {
                let at = InkAnchor(section: section.origin, line: section.lineOffset + i, segment: 0)
                if let row = BarRow(line, beatsPerBar: bar) {
                    chordLines += 1
                    var chord = -1
                    // `{x_beats}` under a bar row gives each struck chord its own beats, whatever the bars say; holds after a chord add nothing.
                    let entered = line.beats.flatMap { $0.count == line.timedChordCount ? $0 : nil }
                    for slots in row.bars {
                        let each = slots.count < bar ? bar / slots.count : 1
                        for (n, slot) in slots.enumerated() {
                            let held = n == slots.count - 1 ? max(bar - each * n, each) : each
                            if slot != nil {
                                chord += 1
                                let beats = entered?[chord] ?? held
                                entries.append(Entry(anchor: at.segment(chord), start: start, beats: beats, chord: slot))
                                start += beats
                                continue
                            } else if entered != nil, !entries.isEmpty {
                                continue
                            }
                            Self.hold(held, at: start, in: &entries, sectionFrom: firstEntry)
                            start += held
                        }
                    }
                    continue
                }
                let chords = line.segments.indices.filter { line.segments[$0].chord != nil }
                guard !chords.isEmpty else {
                    // A sung line with no chord is still played: the chord before it keeps sounding through it.
                    let held = BeatGuess.beats(ofChordlessLine: line, beatsPerBar: bar)
                    if held > 0, !entries.isEmpty {
                        Self.hold(held, at: start, in: &entries, sectionFrom: firstEntry)
                        start += held
                    }
                    continue
                }
                // Beats entered win; a line with none is guessed from its words (BeatGuess), so every song with chords has a timeline.
                let entered = line.beats.flatMap { $0.count == chords.count ? $0 : nil }
                chordLines += 1
                if entered == nil { guessedLines += 1 }
                let beats = entered ?? BeatGuess.beats(for: line, beatsPerBar: bar)
                for (n, segment) in chords.enumerated() {
                    let held = beats[n]
                    entries.append(Entry(anchor: at.segment(segment), start: start, beats: held, chord: line.segments[segment].chord))
                    start += held
                }
            }
            if entries.count > firstEntry {
                entries[firstEntry].opensSection = true
                sectionStarts[section.origin] = entries[firstEntry].start
            }
            if let label = section.label, length[label] == nil, start > first {
                length[label] = start - first
                starts[label] = first
            }
        }
        guard !entries.isEmpty else { return nil }
    }

    /// `beats` more of the chord sounding at `start`: the section's own last chord grows; a chord of an earlier section, which its repeats must
    /// replay at its own length, sounds on in a new entry; after a repeat or before any chord, the stretch has no chord.
    private static func hold(_ beats: Int, at start: Int, in entries: inout [Entry], sectionFrom firstEntry: Int) {
        if entries.count > firstEntry, entries[entries.count - 1].replays == nil {
            entries[entries.count - 1].beats += beats
            return
        }
        let last = entries.last.flatMap { $0.replays == nil ? $0 : nil }
        entries.append(Entry(anchor: last?.anchor, start: start, beats: beats, chord: last?.chord))
    }

    /// Every chord of the song in the order it is played: a repeated section plays its chords again, as many times as the repeat says.
    public var played: [Played] {
        var out: [Played] = []
        for entry in entries {
            guard let replay = entry.replays else {
                out.append(Played(chord: entry.chord, start: entry.start, beats: entry.beats, opensSection: entry.opensSection))
                continue
            }
            let source = entries.filter { $0.replays == nil && $0.start >= replay.from && $0.end <= replay.from + replay.length }
            var offset = 0
            while offset + replay.length <= entry.beats, replay.length > 0 {
                for (n, inner) in source.enumerated() {
                    out.append(
                        Played(
                            chord: inner.chord, start: entry.start + offset + inner.start - replay.from, beats: inner.beats, opensSection: offset == 0 && n == 0
                        ))
                }
                offset += replay.length
            }
        }
        return out
    }

    /// The song beats of the section the chart draws at `origin`, from its first beat to where the next section opens (a practice loop plays them,
    /// PLS-751); nil for a section with no beats.
    public func sectionBeats(_ origin: Int) -> Range<Int>? {
        guard let start = sectionStarts[origin] else { return nil }
        let end = entries.first { $0.opensSection && $0.start > start }?.start ?? totalBeats
        return end > start ? start..<end : nil
    }

    /// The entry sounding on song beat `beat`; nil before the song and after its last beat.
    public func entry(atBeat beat: Int) -> Entry? {
        guard beat >= 0, beat < totalBeats else { return nil }
        var low = 0
        var high = entries.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if entries[mid].start <= beat { low = mid } else { high = mid - 1 }
        }
        return entries[low]
    }
}
