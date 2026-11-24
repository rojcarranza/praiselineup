import Foundation

/// Times a chart's chords from a recording's timed lyrics (PLS-706 part 2). The words of the chart are matched to the words of the timed
/// lyrics, which gives the second a sung chord starts; a bar grid at the song's tempo is fitted to those seconds, each chord starts on a bar
/// line, half bar or beat of it, and the beats between one chord's start and the next one's are what the chart keeps (`{x_beats}`).
enum ChordTiming {
    /// The beats to write into the chart: one line's chords, in the order they stand (`ChartLineModel.beats`).
    struct Line: Equatable {
        var section: Int
        var line: Int
        var beats: [Int]
    }

    struct Plan: Equatable {
        /// Only the lines whose beats change.
        var lines: [Line]
        /// How many chords the recording's words gave a start, of the `chords` the chart holds.
        var timed: Int
        var chords: Int
        /// The bars before the first sung chord, when the chart's intro rows were stretched to fill them; 0 when it has none.
        var introBars: Int
        /// The tempo the recording's beats were counted at: the chart's, or one within 2% of it that puts more lines on a bar line or half bar.
        var tempo: Double
    }

    /// The longest a chord may be held, in bars: a gap longer than this is the recording playing something the chart does not hold, not one chord.
    private static let longestHold = 16
    /// A run of this many words in a row matching in both texts is what a match has to be part of; a word alone is as likely a coincidence.
    private static let shortestRun = 3

    /// nil when the recording's words match too few of the chart's chords to trust: fewer than three, or under a third of the chart's.
    /// `sections` are the chart's own, repeats not folded, as the editor shows them.
    static func plan(sections: [ChartSectionModel], beatsPerBar: Int, tempo: Double, lyrics: TimedLyrics) -> Plan? {
        var leftAsTyped = false
        return plan(sections: sections, beatsPerBar: beatsPerBar, tempo: tempo, lyrics: lyrics, leftAsTyped: &leftAsTyped)
    }

    /// `leftAsTyped` is set when there was no plan only because the beats of the chords the recording's words matched are already as it would
    /// set them or were typed (a chart this timing saved before): the recording does match the chart, there is nothing left to time.
    static func plan(sections: [ChartSectionModel], beatsPerBar: Int, tempo: Double, lyrics: TimedLyrics, leftAsTyped: inout Bool) -> Plan? {
        let bar = max(beatsPerBar, 1)
        guard tempo > 0 else { return nil }
        var anchored = sections
        for i in anchored.indices { anchored[i].origin = i }
        guard let timeline = ChordTimeline(sections: anchored, beatsPerBar: bar) else { return nil }

        let (chartWords, wordOfChord) = chartWords(of: sections, beatsPerBar: bar)
        let sung = lyrics.words
        let secondOfWord = trustedSeconds(chart: chartWords, sung: sung)

        // The entries that are a chord of the chart (the first entry of each anchor; later ones with the same anchor are holds).
        var entryOf: [InkAnchor: Int] = [:]
        for (i, entry) in timeline.entries.enumerated() where entry.chord != nil && entry.replays == nil {
            if let anchor = entry.anchor, entryOf[anchor] == nil { entryOf[anchor] = i }
        }
        var seconds: [Int: Double] = [:]
        for (anchor, word) in wordOfChord {
            if let entry = entryOf[anchor], let second = secondOfWord[word] { seconds[entry] = second }
        }
        guard seconds.count >= 3, seconds.count * 3 >= entryOf.count else { return nil }
        // Beats someone typed for a line win over the recording's: its chords keep what they play and are not timed.
        for entry in seconds.keys {
            guard let at = timeline.entries[entry].anchor else { continue }
            let model = sections[at.section].lines[at.line]
            if let typed = model.beats, typed.count == model.segments.filter({ $0.chord != nil }).count { seconds[entry] = nil }
        }
        guard seconds.count >= 3 else { leftAsTyped = true; return nil }

        // A word in the middle of a line is only guessed, so the grid is judged on the words the recording says exactly: the first of each line.
        let exact = secondOfWord.values.filter { second in lyrics.lines.contains { abs($0.start - second) < 0.001 } }.sorted()
        guard let fit = fit(seconds, judging: exact.count >= 3 ? exact : seconds.values.sorted(), tempo: tempo, bar: bar) else { return nil }
        let starts = fit.starts
        let known = starts.keys.sorted()
        guard known.count >= 3 else { return nil }

        // What each line plays now, so a chord the recording did not time keeps its beats.
        func line(of entry: Int) -> (section: Int, line: Int, segment: Int)? {
            timeline.entries[entry].anchor.map { ($0.section, $0.line, $0.segment) }
        }
        func own(_ entry: Int) -> Int {
            guard let at = line(of: entry) else { return timeline.entries[entry].beats }
            let model = sections[at.section].lines[at.line]
            if BarRow(model, beatsPerBar: bar) != nil { return timeline.entries[entry].beats }
            let chords = model.segments.indices.filter { model.segments[$0].chord != nil }
            guard let n = chords.firstIndex(of: at.segment) else { return timeline.entries[entry].beats }
            return (model.beats.flatMap { $0.count == chords.count ? $0 : nil } ?? BeatGuess.beats(for: model, beatsPerBar: bar))[n]
        }

        var assigned: [Int: Int] = [:]
        // The beats between two timed chords belong to the first, less what the chords and holds between them play as they are.
        for (k, entry) in known.enumerated() where k + 1 < known.count {
            let next = known[k + 1]
            let range = (entry + 1)..<next
            guard !timeline.entries[range].contains(where: { $0.replays != nil }) else { continue }
            let between = timeline.entries[range].map(\.beats).reduce(0, +)
            let beats = starts[next]! - starts[entry]! - (timeline.entries[entry].beats - own(entry)) - between
            if beats >= 1, beats <= longestHold * bar { assigned[entry] = beats }
        }

        // The intro rows have no words to time: they fill the bars before the first sung chord.
        var introBars = 0
        let first = known[0]
        let intro = (0..<first).filter { entry in
            guard timeline.entries[entry].replays == nil, let at = line(of: entry), timeline.entries[entry].chord != nil else { return false }
            let row = sections[at.section].lines[at.line]
            // Beats someone typed for an intro row win over the recording's, as they do for a sung line.
            if BarRow(row, beatsPerBar: bar) != nil, let typed = row.beats, typed.count == row.timedChordCount { return false }
            return BarRow(row, beatsPerBar: bar) != nil
        }
        if !intro.isEmpty {
            let others = (0..<first).filter { !intro.contains($0) }.map { timeline.entries[$0].beats }.reduce(0, +)
            let room = starts[first]! - others
            let bars = room / bar
            if room >= intro.count, !timeline.entries[0..<first].contains(where: { $0.replays != nil }) {
                introBars = bars
                let each = bars >= intro.count ? bars / intro.count * bar : room / intro.count
                for (n, entry) in intro.enumerated() {
                    assigned[entry] = n == intro.count - 1 ? room - each * (intro.count - 1) : each
                }
            }
        }

        // One line's beats are all its chords', so a line with one timed chord writes the others' as they play now.
        var touched: [String: Line] = [:]
        for (entry, beats) in assigned.sorted(by: { $0.key < $1.key }) {
            guard let at = line(of: entry) else { continue }
            let model = sections[at.section].lines[at.line]
            let isBarRow = BarRow(model, beatsPerBar: bar) != nil
            let chords = isBarRow ? model.timedChordCount : model.segments.filter { $0.chord != nil }.count
            let ordinal = isBarRow ? at.segment : model.segments.indices.filter { model.segments[$0].chord != nil }.firstIndex(of: at.segment)
            guard let n = ordinal, n < chords else { continue }
            let key = "\(at.section).\(at.line)"
            if touched[key] == nil {
                let current = model.beats.flatMap { $0.count == chords ? $0 : nil }
                let guess = isBarRow ? [] : BeatGuess.beats(for: model, beatsPerBar: bar)
                let barBeats = (0..<chords).map { c in entryOf[InkAnchor(section: at.section, line: at.line, segment: c)].map { timeline.entries[$0].beats } ?? bar }
                touched[key] = Line(section: at.section, line: at.line, beats: current ?? (isBarRow ? barBeats : guess))
            }
            touched[key]?.beats[n] = beats
        }
        let lines = touched.values.filter { new in sections[new.section].lines[new.line].beats != new.beats }
            .sorted { ($0.section, $0.line) < ($1.section, $1.line) }
        guard !lines.isEmpty else { leftAsTyped = true; return nil }
        return Plan(lines: lines, timed: known.count, chords: entryOf.count, introBars: introBars, tempo: fit.tempo)
    }

    // MARK: Reading the chart

    /// The chart's sung words, letters only and lower case, in order, and for each chord of a line that is not a bar row the word it
    /// starts at (a chord inside a word takes that word; a chord after the last word of its line has none).
    static func chartWords(of sections: [ChartSectionModel], beatsPerBar: Int) -> (words: [String], wordOfChord: [InkAnchor: Int]) {
        var words: [String] = []
        var wordOfChord: [InkAnchor: Int] = [:]
        for (s, section) in sections.enumerated() where section.repeatOf == nil {
            for (l, line) in section.lines.enumerated() where BarRow(line, beatsPerBar: beatsPerBar) == nil {
                var waiting: [Int] = []
                var current = ""
                var currentIndex = 0
                func finish() {
                    let word = current.lowercased().filter(\.isLetter)
                    if !word.isEmpty { words.append(word) }
                    current = ""
                }
                for (k, segment) in line.segments.enumerated() {
                    if segment.chord != nil {
                        if !current.isEmpty, let c = segment.text.first, c.isLetter { wordOfChord[InkAnchor(section: s, line: l, segment: k)] = currentIndex }
                        else { waiting.append(k) }
                    }
                    for c in segment.text {
                        if c.isLetter || c == "'" || c == "\u{2019}" {
                            if current.isEmpty {
                                currentIndex = words.count
                                for k in waiting { wordOfChord[InkAnchor(section: s, line: l, segment: k)] = currentIndex }
                                waiting = []
                            }
                            current.append(c)
                        } else {
                            finish()
                        }
                    }
                }
                finish()
            }
        }
        return (words, wordOfChord)
    }

    /// The second each chart word is sung, for the words that are part of a run of matching words between the chart and the recording.
    static func trustedSeconds(chart: [String], sung: [TimedLyrics.Word]) -> [Int: Double] {
        let difference = sung.map(\.text).difference(from: chart)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        let pairs = zip(chart.indices.filter { !removed.contains($0) }, sung.indices.filter { !inserted.contains($0) }).map { ($0, $1) }
        var out: [Int: Double] = [:]
        var run = 0
        for i in pairs.indices {
            run = i > 0 && pairs[i].0 == pairs[i - 1].0 + 1 && pairs[i].1 == pairs[i - 1].1 + 1 ? run + 1 : 1
            if run == shortestRun { for back in (i - shortestRun + 1)...i { out[pairs[back].0] = sung[pairs[back].1].start } }
            else if run > shortestRun { out[pairs[i].0] = sung[pairs[i].1].start }
        }
        return out
    }

    // MARK: The bar grid

    /// What a tempo makes of the seconds: where each chord starts, in beats from the first bar line, and how many of them the recording
    /// sang within `closeBeats` of a place the grid puts a chord.
    struct Fit: Equatable {
        var tempo: Double
        var starts: [Int: Int]
        var onGrid: Int
    }

    /// How near, in beats, a chord's second must be to a bar line or half bar to count as on it.
    static let closeBeats = 0.5

    /// The best fit of `seconds` (a second per entry; `judging` are the seconds the recording says exactly) to a grid of bars at the chart's `tempo`
    /// or one within 2% of it: another tempo has to put at least two more of the judged seconds on the grid, so the chart's own tempo wins unless
    /// the recording plainly plays another. The window stays small because lines about 8 s apart also fit a grid every 12% of tempo (12-beat
    /// lines at 88 as well as 16-beat lines at 117), and the seconds cannot say which is the band's: a chart within 2% of another grid's tempo is fitted to that grid, and one near none is refused.
    /// nil when under 75% of the judged seconds end up near the grid.
    static func fit(_ seconds: [Int: Double], judging: [Double], tempo: Double, bar: Int) -> Fit? {
        let own = grid(seconds, judging: judging, tempo: tempo, bar: bar)
        var best = own
        let margin = max(2, (judging.count + 9) / 10)
        var candidate = (tempo * 0.98 * 2).rounded(.up) / 2
        while candidate <= tempo * 1.02 {
            let other = grid(seconds, judging: judging, tempo: candidate, bar: bar)
            let closer = abs(other.tempo - tempo) < abs(best.tempo - tempo)
            if other.onGrid >= own.onGrid + margin, other.onGrid > best.onGrid || (other.onGrid == best.onGrid && closer) { best = other }
            candidate += 0.5
        }
        return best.onGrid * 4 >= judging.count * 3 ? best : nil
    }

    /// The fit at one tempo. The bar lines fall where most of the seconds are within a beat of one; each chord starts on the nearest bar line
    /// or half bar after that (a bar of 4 or more beats splits in half; a shorter one is not split). Starts must grow: a chord that does not
    /// start after the one before it gets none.
    static func grid(_ seconds: [Int: Double], judging: [Double], tempo: Double, bar: Int) -> Fit {
        let beatSeconds = 60 / tempo
        let barSeconds = beatSeconds * Double(bar)
        func distance(_ t: Double, _ phase: Double, _ period: Double) -> Double {
            var d = (t - phase).truncatingRemainder(dividingBy: period)
            if d < 0 { d += period }
            return min(d, period - d)
        }
        let times = judging
        var best = (count: -1, spread: Double.infinity, phase: 0.0)
        let steps = 480
        for step in 0..<steps {
            let phase = barSeconds * Double(step) / Double(steps)
            let near = times.filter { distance($0, phase, barSeconds) < beatSeconds }.count
            let spread = times.map { distance($0, phase, barSeconds) }.reduce(0, +)
            if near > best.count || (near == best.count && spread < best.spread) { best = (near, spread, phase) }
        }
        let half = bar % 2 == 0 && bar >= 4 ? bar / 2 : bar
        var out: [Int: Int] = [:]
        var last = -1
        for entry in seconds.keys.sorted() {
            let x = max((seconds[entry]! - best.phase) / beatSeconds, 0)
            let start = Int((x / Double(half)).rounded()) * half
            guard start > last else { continue }
            out[entry] = start
            last = start
        }
        let onGrid = judging.filter { second in
            let x = max((second - best.phase) / beatSeconds, 0)
            return abs(x - (x / Double(half)).rounded() * Double(half)) <= closeBeats
        }.count
        return Fit(tempo: tempo, starts: out, onGrid: onGrid)
    }
}
