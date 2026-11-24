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
    }

    /// The longest a chord may be held, in bars: a gap longer than this is the recording playing something the chart does not hold, not one chord.
    private static let longestHold = 16
    /// A run of this many words in a row matching in both texts is what a match has to be part of; a word alone is as likely a coincidence.
    private static let shortestRun = 3

    /// nil when the recording's words match too few of the chart's chords to trust: fewer than three, or under a third of the chart's.
    /// `sections` are the chart's own, repeats not folded, as the editor shows them.
    static func plan(sections: [ChartSectionModel], beatsPerBar: Int, tempo: Double, lyrics: TimedLyrics) -> Plan? {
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

        let beatSeconds = 60 / tempo
        let starts = quantized(seconds, beatSeconds: beatSeconds, bar: bar)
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
            return BarRow(sections[at.section].lines[at.line], beatsPerBar: bar) != nil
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
        guard !lines.isEmpty else { return nil }
        return Plan(lines: lines, timed: known.count, chords: entryOf.count, introBars: introBars)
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

    /// The start, in beats from the first bar line, of each entry that has a second. The bar lines fall where most of the seconds are within a
    /// beat of one; a chord within a beat of a bar line is on it, else within half a beat of the middle of a bar is on that, else on its nearest
    /// beat. Starts must grow: a chord that does not start after the one before it gets none.
    static func quantized(_ seconds: [Int: Double], beatSeconds: Double, bar: Int) -> [Int: Int] {
        let barSeconds = beatSeconds * Double(bar)
        func distance(_ t: Double, _ phase: Double) -> Double {
            var d = (t - phase).truncatingRemainder(dividingBy: barSeconds)
            if d < 0 { d += barSeconds }
            return min(d, barSeconds - d)
        }
        let times = seconds.values.sorted()
        var best = (count: -1, spread: Double.infinity, phase: 0.0)
        let steps = 480
        for step in 0..<steps {
            let phase = barSeconds * Double(step) / Double(steps)
            let near = times.filter { distance($0, phase) < beatSeconds }.count
            let spread = times.map { distance($0, phase) }.reduce(0, +)
            if near > best.count || (near == best.count && spread < best.spread) { best = (near, spread, phase) }
        }
        let half = bar % 2 == 0 && bar >= 4 ? Double(bar / 2) : Double(bar)
        var out: [Int: Int] = [:]
        var last = -1
        for entry in seconds.keys.sorted() {
            let x = max((seconds[entry]! - best.phase) / beatSeconds, 0)
            let wholeBar = (x / Double(bar)).rounded() * Double(bar)
            let halfBar = (x / half).rounded() * half
            let start = abs(x - wholeBar) <= 1 ? wholeBar : abs(x - halfBar) <= 0.5 ? halfBar : x.rounded()
            guard Int(start) > last else { continue }
            out[entry] = Int(start)
            last = Int(start)
        }
        return out
    }
}
