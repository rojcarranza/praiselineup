import Foundation

/// Where each chord of a chart falls in time (PRD 6.3, Q16): the beats every chord is played, in the order the song is played. The click's beat
/// count looks up the chord sounding, which the chart then lights.
///
/// The beats come from what the song editor saved with the chart (`{x_beats: 4 2 2}` under a line, `ChartLineModel.beats`) and from bar rows
/// ("| C / / / |", whose held beats are known; a bar with fewer chords than beats shares the bar between them, the last taking what is left). A chord line with neither
/// is guessed from its words, a beat a syllable scaled to whole bars (`BeatGuess`). A song with no chord has no timeline, so nothing lights for it.
struct ChordTimeline: Equatable {
    /// One chord, or one stretch of the song with no chord to light (a section that plays again).
    struct Entry: Equatable {
        /// The chord on the chart: its line, and its segment (a bar row's segment is the chord's number in the row). nil for a repeat.
        var anchor: InkAnchor?
        /// The beat, from the first beat after the count-in, where it starts.
        var start: Int
        var beats: Int
        var end: Int { start + beats }
    }

    private(set) var entries: [Entry] = []
    /// The beats of the whole song.
    var totalBeats: Int { entries.last?.end ?? 0 }

    /// The timeline of `sections` as the chart draws them: repeats folded and `origin` set (`anchoredToChart`), so the anchors are the chart's own.
    /// nil when no line has beats entered and the chart has no bar row.
    init?(sections: [ChartSectionModel], beatsPerBar: Int) {
        let bar = max(beatsPerBar, 1)
        var timed = false
        var length: [String: Int] = [:]
        var start = 0
        for section in sections {
            if section.repeatOf != nil {
                let target = section.repeatTarget.flatMap { length[$0] } ?? 0
                let beats = target * (section.repeatCount ?? 1)
                if beats > 0 { entries.append(Entry(anchor: nil, start: start, beats: beats)); start += beats }
                continue
            }
            let first = start
            for (i, line) in section.lines.enumerated() {
                let at = InkAnchor(section: section.origin, line: section.lineOffset + i, segment: 0)
                if let row = BarRow(line, beatsPerBar: bar) {
                    timed = true
                    var chord = -1
                    for slots in row.bars {
                        let each = slots.count < bar ? bar / slots.count : 1
                        for (n, slot) in slots.enumerated() {
                            let held = n == slots.count - 1 ? max(bar - each * n, each) : each
                            if slot != nil {
                                chord += 1
                                entries.append(Entry(anchor: at.segment(chord), start: start, beats: held))
                            } else if entries.isEmpty {
                                entries.append(Entry(anchor: nil, start: start, beats: held))
                            } else {
                                entries[entries.count - 1].beats += held
                            }
                            start += held
                        }
                    }
                    continue
                }
                let chords = line.segments.indices.filter { line.segments[$0].chord != nil }
                guard !chords.isEmpty else { continue }
                // Beats entered win; a line with none is guessed from its words (BeatGuess), so every song with chords has a timeline.
                let beats = line.beats.flatMap { $0.count == chords.count ? $0 : nil } ?? BeatGuess.beats(for: line, beatsPerBar: bar)
                if beats != nil { timed = true }
                for (n, segment) in chords.enumerated() {
                    let held = beats?[n] ?? bar
                    entries.append(Entry(anchor: at.segment(segment), start: start, beats: held))
                    start += held
                }
            }
            if let label = section.label, length[label] == nil, start > first { length[label] = start - first }
        }
        guard timed, !entries.isEmpty else { return nil }
    }

    /// The entry sounding on song beat `beat`; nil before the song and after its last beat.
    func entry(atBeat beat: Int) -> Entry? {
        guard beat >= 0, beat < totalBeats else { return nil }
        var low = 0, high = entries.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if entries[mid].start <= beat { low = mid } else { high = mid - 1 }
        }
        return entries[low]
    }
}
