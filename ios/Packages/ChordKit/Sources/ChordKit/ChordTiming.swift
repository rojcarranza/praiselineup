import Foundation

/// Times a chart's chords from a recording's timed lyrics (PLS-706 part 2). The words of the chart are matched to the words of the timed
/// lyrics, which gives the second a sung chord starts; a bar grid at the song's tempo is fitted to those seconds, each chord starts on a bar
/// line, half bar or beat of it, and the beats between one chord's start and the next one's are what the chart keeps (`{x_beats}`). It also
/// reads the play order from the recording (part 3): intro rows, sections the recording plays again and sections it sings before the place the
/// chart writes them become a `{x_order: ...}` line the chart is not drawn from (`Plan.order`).
public enum ChordTiming: Sendable {
    /// The beats to write into the chart: one line's chords, in the order they stand (`ChartLineModel.beats`).
    public struct Line: Equatable, Codable, Sendable {
        public var section: Int
        public var line: Int
        public var beats: [Int]

        public init(section: Int, line: Int, beats: [Int]) {
            self.section = section
            self.line = line
            self.beats = beats
        }
    }

    public struct Plan: Equatable, Sendable {
        /// Only the lines whose beats change.
        public var lines: [Line]
        /// How many chords the recording's words gave a start, of the `chords` the chart holds.
        public var timed: Int
        public var chords: Int
        /// The bars before the first sung chord that the chart's intro rows fill, stretched or played over; 0 when it has none.
        var introBars: Int
        /// The tempo the recording's beats were counted at: the chart's, or one within 2% of it that puts more lines on a bar line or half bar.
        public var tempo: Double
        /// The sections the recording plays again that the chart does not say so for, in the order they are played.
        public var repeats: [Repeat] = []
        /// The names of all the chart's sections in the order the recording plays them, repeats written out (`ChordPro.settingOrder`); nil when
        /// there is no repeat to write and the recording sings the sections in the order the chart writes them.
        public var order: [String]?
    }

    /// A section played again where the chart has it once: after the chart's section `after`, or the intro row played a few times over.
    public struct Repeat: Equatable, Sendable {
        /// The chart's section the repeat stands right after.
        public var after: Int
        /// The section played again, by its label.
        public var label: String
        /// How many more times it is played.
        public var count = 1
    }

    /// The longest a chord may be held, in bars: a gap longer than this is the recording playing something the chart does not hold, not one chord.
    private static let longestHold = 16
    /// A run of this many words in a row matching in both texts is what a match has to be part of; a word alone is as likely a coincidence.
    private static let shortestRun = 3

    /// nil when the recording's words match too few of the chart's chords to trust: fewer than three, or under a third of the chart's. It is also
    /// nil when fewer than three matched chords are left without beats (typed, or timed and saved before), when the lines miss the bar grid at
    /// every tempo within 2% of the chart's, and when no line would change: the caller tells these apart by planning again on the chart without its beats.
    /// A plan with no line to change is still a plan when it has an order to write. `sections` are the chart's own, repeats not folded, as the editor shows them.
    /// `saved` is the play order the chart already says: the recording's is then not written over it, and the chart is timed as that order plays it. Where
    /// it plays a section again after the section the recording sings that section again after, the chord before is held up to where the recording
    /// starts it, as the first timing held it.
    /// One the chart no longer fits plays nothing (`playing(in:)`), so it counts as none and the recording's order is planned in its place.
    public static func plan(sections: [ChartSectionModel], beatsPerBar: Int, tempo: Double, lyrics: TimedLyrics, order saved: [String]? = nil) -> Plan? {
        let bar = max(beatsPerBar, 1)
        guard tempo > 0 else { return nil }
        let existing = sections.fitting(saved)
        // The chart is matched to the recording's words in the order its sections are first played, which the order it says gives, or else the
        // order the recording first sings them in: a chart that writes the chorus after both verses is sung verse, chorus, verse. A section sung
        // before the place the chart writes it is timed from that first time, and the plan is made as if the chart were written in that order.
        let sequence: [Int]
        if let existing {
            sequence = sections.firstPlayed(in: existing)
        } else {
            let written = chartWords(of: sections, beatsPerBar: bar)
            sequence =
                (isOrderable(sections) ? sungOrder(sections: sections, wordRanges: written.ranges, chart: written.words, sung: lyrics.words) : nil)
                ?? Array(sections.indices)
        }
        let played = sequence.map { sections[$0] }
        let (chartWords, wordOfChord, wordRanges) = chartWords(of: played, beatsPerBar: bar)
        let orderable = existing == nil && isOrderable(played)
        let reordered = existing == nil && sequence != Array(sections.indices)
        // With an order the chart says, the later times are not written: they say where the order's own replays start, as the first timing found them.
        let all = orderable || existing != nil ? laterPasses(sections: played, wordRanges: wordRanges, chart: chartWords, sung: lyrics.words) : []
        // A section the recording sings again is read once, from its first time. A time that ends up not written as a repeat is read as
        // sung words again, so it costs the chart's own timing nothing: plan again without it.
        var dropped = Set<Pass>()
        while true {
            let result = attempt(
                sections: played, bar: bar, tempo: tempo, lyrics: lyrics, orderable: orderable, reordered: reordered, existing: existing,
                words: (chartWords, wordOfChord, wordRanges), passes: all.filter { !dropped.contains($0) })
            if !result.lost.isEmpty {
                dropped.formUnion(result.lost)
                continue
            }
            if result.plan == nil, dropped.count < all.count {
                dropped = Set(all)
                continue
            }
            // The plan's places are in the played order; the chart's lines are where it writes them.
            return result.plan.map { plan in
                var plan = plan
                plan.lines = plan.lines.map { Line(section: sequence[$0.section], line: $0.line, beats: $0.beats) }.sorted {
                    ($0.section, $0.line) < ($1.section, $1.line)
                }
                plan.repeats = plan.repeats.map { Repeat(after: sequence[$0.after], label: $0.label, count: $0.count) }
                return plan
            }
        }
    }

    /// Whether the chart's sections can be named in a play order: every section with lines has its own label, with no count on it, that an
    /// `{x_order}` line reads back as the same one name, and every repeat the chart has points at one of them.
    public static func isOrderable(_ sections: [ChartSectionModel]) -> Bool {
        let own = sections.filter { $0.repeatOf == nil && !$0.lines.isEmpty }
        let labels = own.compactMap(\.label)
        guard labels.count == own.count, Set(labels).count == labels.count,
            labels.allSatisfy({ ChartSectionModel.withoutCount($0) == $0 && ChordPro.orderNames($0) == [$0] })
        else { return false }
        return sections.allSatisfy { $0.repeatOf == nil || $0.repeatTarget.map(labels.contains) == true }
    }

    /// `sections` are in the order they are first played, and `reordered` says that is not the order the chart writes them in, so the order is written whatever the repeats.
    private static func attempt(
        sections: [ChartSectionModel], bar: Int, tempo: Double, lyrics: TimedLyrics, orderable: Bool, reordered: Bool, existing: [String]?,
        words: (words: [String], wordOfChord: [InkAnchor: Int], ranges: [Int: Range<Int>]), passes: [Pass]
    ) -> (plan: Plan?, lost: Set<Pass>) {
        var anchored = sections
        for i in anchored.indices { anchored[i].origin = i }
        guard let timeline = ChordTimeline(sections: anchored.playing(in: existing), beatsPerBar: bar) else { return (nil, []) }
        let (chartWords, wordOfChord, wordRanges) = words
        var skipped = Set<Int>()
        for pass in passes { skipped.formUnion(pass.from..<(pass.from + pass.count)) }
        let allSung = lyrics.words
        let sung = allSung.indices.filter { !skipped.contains($0) }.map { allSung[$0] }
        let secondOfWord = trustedSeconds(chart: chartWords, sung: sung)

        let entryOf = chordEntries(of: timeline)
        var seconds: [Int: Double] = [:]
        for (anchor, word) in wordOfChord {
            if let entry = entryOf[anchor], let second = secondOfWord[word] { seconds[entry] = second }
        }
        guard seconds.count >= 3, seconds.count * 3 >= entryOf.count else { return (nil, []) }
        // Beats someone typed for a line win over the recording's: its chords keep what they play and are not timed.
        for entry in seconds.keys {
            guard let at = timeline.entries[entry].anchor else { continue }
            let model = sections[at.section].lines[at.line]
            if let typed = model.beats, typed.count == model.segments.filter({ $0.chord != nil }).count { seconds[entry] = nil }
        }
        guard seconds.count >= 3 else { return (nil, []) }

        // A word in the middle of a line is only guessed, so the grid is judged on the words the recording says exactly: the first of each line.
        let exact = secondOfWord.values.filter { second in lyrics.lines.contains { abs($0.start - second) < 0.001 } }.sorted()
        guard let fit = fit(seconds, judging: exact.count >= 3 ? exact : seconds.values.sorted(), tempo: tempo, bar: bar) else { return (nil, []) }
        let starts = fit.starts
        let known = starts.keys.sorted()
        guard known.count >= 3 else { return (nil, []) }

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

        // The section each chord entry is in, and where the chords of the sections after one begin among the entries.
        func section(of entry: Int) -> Int { line(of: entry)?.section ?? Int.max }
        func entryIndex(atBeat beat: Int?) -> Int { beat.flatMap { b in timeline.entries.firstIndex { $0.start >= b } } ?? timeline.entries.count }
        func nextSectionStart(after section: Int) -> Int? { timeline.sectionStarts.filter { $0.key > section }.values.min() }

        // Where the order the chart says plays a section again: the entry each run of replays of one section starts at, that section, and the
        // section played last before it.
        var replayRuns: [(entry: Int, section: Int, after: Int)] = []
        if existing != nil {
            var after: Int?
            for (i, entry) in timeline.entries.enumerated() {
                guard let replay = entry.replays else {
                    if let s = entry.anchor?.section { after = s }
                    continue
                }
                guard i == 0 || timeline.entries[i - 1].replays?.from != replay.from, let after,
                    let section = timeline.sectionStarts.first(where: { $0.value == replay.from })?.key
                else { continue }
                replayRuns.append((i, section, after))
            }
        }

        // The sections the recording plays again where the chart has them once, with the beat each later time starts on. With an order the chart
        // says, a later time is the start of the order's replay of that section right where the recording sings it (`replayBeat`, by its entry).
        var again: [Candidate] = []
        var replayBeat: [Int: Int] = [:]
        var lost = Set<Pass>()
        for group in passGroups(passes, in: allSung) {
            guard let after = placement(of: group, sections: sections, wordRanges: wordRanges, secondOfWord: secondOfWord),
                let label = sections[group.section].label
            else {
                lost.formUnion(group.passes)
                continue
            }
            if existing != nil {
                guard let run = replayRuns.first(where: { $0.section == group.section && $0.after == after && replayBeat[$0.entry] == nil }) else {
                    lost.formUnion(group.passes)
                    continue
                }
                replayBeat[run.entry] = fit.beat(of: group.second)
                continue
            }
            again.append(
                Candidate(
                    section: group.section, after: after, count: group.passes.count, beat: fit.beat(of: group.second), label: label, intro: false,
                    passes: group.passes))
        }
        again.sort { ($0.after, $0.beat) < ($1.after, $1.beat) }

        // The intro rows have no words to time. The band plays them over and over until the first sung chord, so the row is played as many
        // times as fills the bars before it; a recording whose intro is no whole number of rows stretches the rows to fill them instead.
        let first = known[0]
        let intro = (0..<first).filter { entry in
            guard timeline.entries[entry].replays == nil, let at = line(of: entry), timeline.entries[entry].chord != nil else { return false }
            let row = sections[at.section].lines[at.line]
            // Beats someone typed for an intro row win over the recording's, as they do for a sung line.
            if BarRow(row, beatsPerBar: bar) != nil, let typed = row.beats, typed.count == row.timedChordCount { return false }
            return BarRow(row, beatsPerBar: bar) != nil
        }
        var introBars = 0
        var introRoom: Int?
        var introFallback = 0
        if !intro.isEmpty, !timeline.entries[0..<first].contains(where: { $0.replays != nil }) {
            let others = (0..<first).filter { !intro.contains($0) }.map { timeline.entries[$0].beats }.reduce(0, +)
            let room = starts[first]! - others
            if room >= intro.count {
                introBars = room / bar
                let rowSection = section(of: intro[0])
                let rowLength = timeline.entries[0..<first].map(\.beats).reduce(0, +)
                // A first sung chord can fall a pickup after the bar line it belongs on, so the bars before it may miss a whole number of rows by a half bar.
                // The chart's first sung chord then takes the difference, so the chords after it start where the recording has them.
                let times = rowLength > 0 ? (room + rowLength / 2) / rowLength : 0
                let shift = room - times * rowLength
                if orderable, intro.count == first, intro.allSatisfy({ section(of: $0) == rowSection }), rowSection < section(of: first),
                    let label = sections[rowSection].label,
                    times >= 2, abs(shift) <= bar / 2
                {
                    again.append(
                        Candidate(section: rowSection, after: rowSection, count: times - 1, beat: 0, label: label, intro: true, shift: shift, passes: []))
                } else {
                    introRoom = room
                }
                introFallback = room
            }
        }

        let replaysBeforeFirst = timeline.entries[0..<first].contains { $0.replays != nil }
        // The beats a timed chord is held for to reach `beat`, less what its own line's holds and the entries in `range` after it play as they are; nil
        // under one beat or over the longest hold.
        func held(_ entry: Int, until beat: Int, over range: Range<Int>) -> Int? {
            let beats = beat - starts[entry]! - (timeline.entries[entry].beats - own(entry)) - timeline.entries[range].map(\.beats).reduce(0, +)
            return beats >= 1 && beats <= longestHold * bar ? beats : nil
        }
        func assignments(_ again: [Candidate]) -> [Int: Int] {
            var assigned: [Int: Int] = [:]
            for (k, entry) in known.enumerated() {
                let following = k + 1 < known.count ? known[k + 1] : nil
                // The last timed chord before a repeat is held up to the beat the recording starts the section again on.
                if let boundary = again.first(where: { b in !b.intro && section(of: entry) <= b.after && (following.map { section(of: $0) > b.after } ?? true) }
                ) {
                    let range = (entry + 1)..<max(entryIndex(atBeat: nextSectionStart(after: boundary.after)), entry + 1)
                    guard !timeline.entries[range].contains(where: { $0.replays != nil }) else { continue }
                    if let beats = held(entry, until: boundary.beat, over: range) { assigned[entry] = beats }
                    continue
                }
                let range = (entry + 1)..<(following ?? timeline.entries.count)
                // A replay of the order the chart says before the next timed chord plays as long as the chart's beats make it, so the chord is held up to
                // the beat the recording starts it on, as the first timing held it; a replay the recording gives no start leaves the chord as it is.
                if let replay = range.first(where: { timeline.entries[$0].replays != nil }) {
                    if let beat = replayBeat[replay], let beats = held(entry, until: beat, over: (entry + 1)..<replay) { assigned[entry] = beats }
                    continue
                }
                // The beats between two timed chords belong to the first, less what the chords and holds between them play as they are.
                guard let next = following, let beats = held(entry, until: starts[next]!, over: range) else { continue }
                assigned[entry] = beats
            }
            if let played = again.first(where: \.intro) {
                assigned[first] = (assigned[first] ?? timeline.entries[first].beats) + played.shift
            } else if replaysBeforeFirst {
                // The order already plays rows again (the intro, from a first timing) before where the click starts the first timed chord; the recording may start it up to a half bar off that,
                // as the first timing wrote it, so the chords after it stay where the recording has them. A first chord left under a beat keeps its beats.
                let shift = starts[first]! - timeline.entries[first].start
                let beats = (assigned[first] ?? timeline.entries[first].beats) + shift
                if shift != 0, abs(shift) <= bar / 2, beats >= 1 { assigned[first] = beats }
            }
            if let room = introRoom {
                let bars = room / bar
                let each = bars >= intro.count ? bars / intro.count * bar : room / intro.count
                for (n, entry) in intro.enumerated() { assigned[entry] = n == intro.count - 1 ? room - each * (intro.count - 1) : each }
            }
            return assigned
        }

        // The repeats at one place hold when the sections they play again, as long as the chart's beats now make them, follow each other from
        // where the recording plays the first, and the last ends where the recording sings what follows. A place that does not hold (the band
        // sings a section a third time, or holds it longer) is left out, and the chords go on as they were timed without it.
        func holds(_ place: [Candidate], _ assigned: [Int: Int]) -> Bool {
            if place[0].intro { return true }
            func final(_ entry: Int) -> Int { assigned[entry] ?? timeline.entries[entry].beats }
            let after = place[0].after
            guard let before = known.last(where: { section(of: $0) <= after }), assigned[before] != nil else { return false }
            var end = place[0].beat
            for repeated in place {
                guard abs(repeated.beat - end) <= bar / 2, let begin = timeline.sectionStarts[repeated.section] else { return false }
                let lo = entryIndex(atBeat: begin)
                let hi = entryIndex(atBeat: nextSectionStart(after: repeated.section))
                let replay = (lo..<max(hi, lo)).map(final).reduce(0, +) * repeated.count
                guard replay > 0 else { return false }
                end = repeated.beat + replay
            }
            let stop = entryIndex(atBeat: nextSectionStart(after: after))
            guard let next = known.first(where: { $0 >= stop }) else { return true }
            let between = (stop..<next).map(final).reduce(0, +)
            return abs(starts[next]! - between - end) <= bar / 2
        }
        var kept = again
        var assigned = assignments(kept)
        while let bad = Dictionary(grouping: kept, by: \.after).sorted(by: { $0.key < $1.key }).first(where: { !holds($0.value, assigned) }) {
            for candidate in bad.value { lost.formUnion(candidate.passes) }
            kept.removeAll { $0.after == bad.key }
            assigned = assignments(kept)
        }
        // The first sung chord takes the intro's difference only if it keeps a beat; otherwise the rows are stretched to the bars instead.
        if let played = kept.firstIndex(where: \.intro), assigned[first, default: 1] < 1 {
            kept.remove(at: played)
            introRoom = introFallback
            assigned = assignments(kept)
        }
        if !lost.isEmpty { return (nil, lost) }
        let repeats = kept.map { Repeat(after: $0.after, label: $0.label, count: $0.count) }
        var order: [String]?
        if !repeats.isEmpty || reordered {
            var names: [String] = []
            for (s, section) in sections.enumerated() {
                if let target = section.repeatTarget {
                    names += Array(repeating: target, count: section.repeatCount ?? 1)
                } else if !section.lines.isEmpty, let label = section.label {
                    names.append(label)
                }
                for repeated in repeats where repeated.after == s { names += Array(repeating: repeated.label, count: repeated.count) }
            }
            order = names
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
                let barBeats = (0..<chords).map { c in
                    entryOf[InkAnchor(section: at.section, line: at.line, segment: c)].map { timeline.entries[$0].beats } ?? bar
                }
                touched[key] = Line(section: at.section, line: at.line, beats: current ?? (isBarRow ? barBeats : guess))
            }
            touched[key]?.beats[n] = beats
        }
        let lines = touched.values.filter { new in sections[new.section].lines[new.line].beats != new.beats }
            .sorted { ($0.section, $0.line) < ($1.section, $1.line) }
        guard !lines.isEmpty || order != nil else { return (nil, []) }
        return (Plan(lines: lines, timed: known.count, chords: entryOf.count, introBars: introBars, tempo: fit.tempo, repeats: repeats, order: order), [])
    }

    // MARK: Play order

    /// A repeat the plan may write, before it is checked against the beats the chords end up with.
    private struct Candidate {
        /// The section played again, and the section the repeat stands after.
        public var section: Int
        public var after: Int
        /// How many more times it is played.
        public var count: Int
        /// The beat the recording starts the first of them on; unused for the intro.
        public var beat: Int
        public var label: String
        /// The intro row played over until the first sung chord, which is whatever the bars before it take.
        var intro: Bool
        /// For the intro: the beats the first sung chord is held more (or less) for, so the chords after it start where the recording has them.
        public var shift = 0
        /// The later times of the sung words the repeat stands for.
        public var passes: [Pass]
    }

    /// One later time the recording sings a section's words: `count` sung words from the sung word `from`.
    public struct Pass: Hashable, Sendable {
        public var section: Int
        public var from: Int
        public var count: Int
    }

    /// Later times in a row, as one repeat of `count` times starting at `second`.
    public struct PassGroup: Equatable, Sendable {
        public var section: Int
        public var passes: [Pass]
        public var second: Double
    }

    /// The fewest words a section needs for its words sung again to be more than a coincidence.
    private static let shortestSection = 8

    /// The times after its first that the recording sings each section's words again, for a section the chart holds once: it has no later
    /// repeat of its own, no other section with the same words, and enough words. A time is where three words in a row match the section's
    /// start and at least 70% of its words are found in order over the stretch that follows.
    static func laterPasses(sections: [ChartSectionModel], wordRanges: [Int: Range<Int>], chart: [String], sung: [TimedLyrics.Word]) -> [Pass] {
        let sungText = sung.map(\.text)
        var out: [Pass] = []
        for (s, range) in wordRanges.sorted(by: { $0.key < $1.key }) {
            let words = Array(chart[range])
            guard words.count >= shortestSection, let label = sections[s].label else { continue }
            let hasRepeat = sections.contains { $0.repeatTarget == label }
            // A section sung to nearly the same words (a verse that only changes a few of them) is the chart's own, not this one again.
            guard !hasRepeat, !hasTwin(s, wordRanges: wordRanges, chart: chart) else { continue }
            var found: [Pass] = []
            var p = 0
            while p + shortestRun <= sungText.count {
                if let end = stretchEnd(of: words, in: sungText, at: p) {
                    found.append(Pass(section: s, from: p, count: end))
                    p += end
                } else {
                    p += 1
                }
            }
            out += found.dropFirst()
        }
        return out
    }

    /// Whether another section of the chart has nearly the same words as section `s`: three words in a row match its start and 70% of its words follow.
    private static func hasTwin(_ s: Int, wordRanges: [Int: Range<Int>], chart: [String]) -> Bool {
        guard let range = wordRanges[s] else { return false }
        let words = Array(chart[range])
        return wordRanges.contains { $0.key != s && stretchEnd(of: words, in: chart, at: $0.value.lowerBound) != nil }
    }

    /// The chart's sections, by their places in the chart, in the order the recording first sings them; nil when that is the order the chart
    /// writes them in, or when the recording cannot say it. Each section with enough words of its own, and no other section with nearly the same
    /// words, is found by its first time (as `laterPasses` finds a time); one of them the recording never sings, or two whose first times overlap,
    /// leaves the order to the chart. A section its words cannot place (rows with no words, a repeat the chart writes, a section too short or
    /// with a twin) keeps the one it is written before: the sections before the first placed one stay first, the rest are played right before
    /// the next placed section written after them, and those after the last stay last.
    static func sungOrder(sections: [ChartSectionModel], wordRanges: [Int: Range<Int>], chart: [String], sung: [TimedLyrics.Word]) -> [Int]? {
        let sungText = sung.map(\.text)
        var first: [Int: (from: Int, count: Int)] = [:]
        for (s, range) in wordRanges {
            let words = Array(chart[range])
            guard words.count >= shortestSection, !hasTwin(s, wordRanges: wordRanges, chart: chart) else { continue }
            guard let found = sungText.indices.lazy.compactMap({ p in stretchEnd(of: words, in: sungText, at: p).map { (p, $0) } }).first else { return nil }
            first[s] = found
        }
        let placed = first.keys.sorted { first[$0]!.from < first[$1]!.from }
        guard placed != placed.sorted() else { return nil }
        // A section's first time may run two words into the next one's, as one later time may into another (`passGroups`), and no more.
        for (a, b) in zip(placed, placed.dropFirst()) where first[b]!.from + 2 < first[a]!.from + first[a]!.count { return nil }
        let lead = sections.indices.prefix { first[$0] == nil }
        var before: [Int: [Int]] = [:]
        var waiting: [Int] = []
        for s in sections.indices.dropFirst(lead.count) {
            if first[s] != nil {
                before[s] = waiting
                waiting = []
            } else {
                waiting.append(s)
            }
        }
        return Array(lead) + placed.flatMap { (before[$0] ?? []) + [$0] } + waiting
    }

    /// How many of the words of `text` from `start` the section's `words` take, when three words in a row match the section's start and at least 70% of
    /// them are found in order over the stretch that follows; nil otherwise.
    private static func stretchEnd(of words: [String], in text: [String], at start: Int) -> Int? {
        guard start + shortestRun <= text.count, Array(text[start..<(start + shortestRun)]) == Array(words[0..<shortestRun]) else { return nil }
        let stretch = Array(text[start..<min(text.count, start + words.count + words.count / 3)])
        var inserted = Set<Int>()
        var removed = Set<Int>()
        for change in stretch.difference(from: words) {
            switch change {
            case .insert(let offset, _, _): inserted.insert(offset)
            case .remove(let offset, _, _): removed.insert(offset)
            }
        }
        guard (words.count - removed.count) * 10 >= words.count * 7, let last = stretch.indices.last(where: { !inserted.contains($0) }) else { return nil }
        return last + 1
    }

    /// The passes of a section that follow each other (the next starts within two words of where the last ends) as one repeat.
    static func passGroups(_ passes: [Pass], in sung: [TimedLyrics.Word]) -> [PassGroup] {
        var groups: [(passes: [Pass], end: Int)] = []
        for pass in passes {
            if let last = groups.last, last.passes[0].section == pass.section, pass.from <= last.end + 2 {
                groups[groups.count - 1] = (last.passes + [pass], pass.from + pass.count)
            } else {
                groups.append(([pass], pass.from + pass.count))
            }
        }
        return groups.map { PassGroup(section: $0.passes[0].section, passes: $0.passes, second: sung[$0.passes[0].from].start) }
    }

    /// The section a repeat stands after: the last one whose first timed word is sung before the repeat starts.
    public static func placement(of group: PassGroup, sections: [ChartSectionModel], wordRanges: [Int: Range<Int>], secondOfWord: [Int: Double]) -> Int? {
        var after: Int?
        for (s, range) in wordRanges.sorted(by: { $0.key < $1.key }) {
            guard let start = range.compactMap({ secondOfWord[$0] }).min(), start < group.second else { continue }
            after = s
        }
        guard let placed = after, placed >= group.section else { return nil }
        return placed
    }

    // MARK: Reading the chart

    /// The entries that are a chord of the chart (the first entry of each anchor; later ones with the same anchor are holds).
    static func chordEntries(of timeline: ChordTimeline) -> [InkAnchor: Int] {
        var entryOf: [InkAnchor: Int] = [:]
        for (i, entry) in timeline.entries.enumerated() where entry.chord != nil && entry.replays == nil {
            if let anchor = entry.anchor, entryOf[anchor] == nil { entryOf[anchor] = i }
        }
        return entryOf
    }

    /// The chart's sung words, letters only and lower case, in order, and for each chord of a line that is not a bar row the word it
    /// starts at (a chord inside a word takes that word; a chord after the last word of its line has none).
    /// `ranges` holds, for each section with words, the range of them.
    static func chartWords(of sections: [ChartSectionModel], beatsPerBar: Int) -> (words: [String], wordOfChord: [InkAnchor: Int], ranges: [Int: Range<Int>]) {
        var words: [String] = []
        var wordOfChord: [InkAnchor: Int] = [:]
        var ranges: [Int: Range<Int>] = [:]
        for (s, section) in sections.enumerated() where section.repeatOf == nil {
            let firstWord = words.count
            defer { if words.count > firstWord { ranges[s] = firstWord..<words.count } }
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
                        if !current.isEmpty, let c = segment.text.first, c.isLetter {
                            wordOfChord[InkAnchor(section: s, line: l, segment: k)] = currentIndex
                        } else {
                            waiting.append(k)
                        }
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
        return (words, wordOfChord, ranges)
    }

    /// The second each chart word is sung, for the words that are part of a run of matching words between the chart and the recording.
    static func trustedSeconds(chart: [String], sung: [TimedLyrics.Word]) -> [Int: Double] {
        let difference = sung.map(\.text).difference(from: chart)
        var removed = Set<Int>()
        var inserted = Set<Int>()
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
            if run == shortestRun {
                for back in (i - shortestRun + 1)...i { out[pairs[back].0] = sung[pairs[back].1].start }
            } else if run > shortestRun {
                out[pairs[i].0] = sung[pairs[i].1].start
            }
        }
        return out
    }

    // MARK: The bar grid

    /// What a tempo makes of the seconds: where each chord starts, in beats from the first bar line, and how many of them the recording
    /// sang within `closeBeats` of a place the grid puts a chord.
    public struct Fit: Equatable, Sendable {
        public var tempo: Double
        public var starts: [Int: Int]
        var onGrid: Int
        /// Whether at least 75% of the steps from one judged second's place on the grid to the next are whole bars.
        var wholeBars = true
        /// Where the first bar line falls, in seconds, and the beats a start is rounded to: what puts a second on the grid.
        public var phase = 0.0
        public var half = 1

        /// The beat on the grid a recording's second falls on.
        public func beat(of second: Double) -> Int {
            let x = max((second - phase) / (60 / tempo), 0)
            return Int((x / Double(half)).rounded()) * half
        }
    }

    /// How near, in beats, a chord's second must be to a bar line or half bar to count as on it.
    static let closeBeats = 0.5

    /// Where `grid` puts the bar lines.
    public enum BarLines: Sendable {
        /// Where most judged seconds are within a beat of a bar line.
        case nearMost
        /// Where the judged seconds come closest to a bar line or half bar, the places `Fit.onGrid` counts.
        case closest
    }

    /// The best fit of `seconds` (a second per entry; `judging` are the seconds the recording says exactly) to a grid of bars at the chart's `tempo`
    /// or one within 2% of it: another tempo has to put at least two more of the judged seconds on the grid, so the chart's own tempo wins unless
    /// the recording plainly plays another. The window stays small because lines about 8 s apart also fit a grid every 12% of tempo (12-beat
    /// lines at 88 as well as 16-beat lines at 117), and the seconds cannot say which is the band's: a chart within 2% of another grid's tempo is fitted to that grid, and one near none is refused.
    /// nil when under 75% of the judged seconds end up near the grid.
    /// The bar lines go `nearMost` first, and a fit refused there is tried again with them `closest` (PLS-776): a recording that drifts a half bar in a
    /// later verse can take the first bar lines to where that verse's lines count as near one, which leaves the other lines at the edge of the half beat
    /// the fit is judged by. The closest grid also holds lines that a wrong tempo spaces an odd number of half bars apart (the hymn's 16-beat lines at
    /// 117 BPM are 14 beats apart at 102), so it is kept only when its lines step in whole bars (`Fit.wholeBars`), as they still do for a band that drifts
    /// in one verse. It is not the first try because a song whose lyric lines are short (a bar and a half, then one) steps in half bars, and is timed `nearMost`.
    public static func fit(_ seconds: [Int: Double], judging: [Double], tempo: Double, bar: Int) -> Fit? {
        for barLines in [BarLines.nearMost, .closest] {
            let allowed = { (fit: Fit) in barLines == .nearMost || fit.wholeBars }
            let own = grid(seconds, judging: judging, tempo: tempo, bar: bar, barLines: barLines)
            var best = own
            let margin = max(2, (judging.count + 9) / 10)
            var candidate = (tempo * 0.98 * 2).rounded(.up) / 2
            while candidate <= tempo * 1.02 {
                let other = grid(seconds, judging: judging, tempo: candidate, bar: bar, barLines: barLines)
                let closer = abs(other.tempo - tempo) < abs(best.tempo - tempo)
                if allowed(other), other.onGrid >= own.onGrid + margin, other.onGrid > best.onGrid || (other.onGrid == best.onGrid && closer) { best = other }
                candidate += 0.5
            }
            if allowed(best), best.onGrid * 4 >= judging.count * 3 { return best }
        }
        return nil
    }

    /// The fit at one tempo, its bar lines placed by `barLines`: each chord starts on the bar line or half bar nearest the second it is sung (a bar
    /// of 4 or more beats splits in half; a shorter one is not split). Starts must grow: a chord that does not start after the one before it gets none.
    public static func grid(_ seconds: [Int: Double], judging: [Double], tempo: Double, bar: Int, barLines: BarLines) -> Fit {
        let beatSeconds = 60 / tempo
        let barSeconds = beatSeconds * Double(bar)
        let half = bar % 2 == 0 && bar >= 4 ? bar / 2 : bar
        func distance(_ t: Double, _ phase: Double, _ period: Double) -> Double {
            var d = (t - phase).truncatingRemainder(dividingBy: period)
            if d < 0 { d += period }
            return min(d, period - d)
        }
        /// The beats from `second` to the nearest bar line or half bar when the first bar line falls at `phase`.
        func off(_ second: Double, _ phase: Double) -> Double {
            let x = max((second - phase) / beatSeconds, 0)
            return abs(x - (x / Double(half)).rounded() * Double(half))
        }
        func near(_ phase: Double) -> Int { judging.filter { distance($0, phase, barSeconds) < beatSeconds }.count }
        var phase = 0.0
        switch barLines {
        case .nearMost:
            var best = (count: -1, spread: Double.infinity)
            let steps = 480
            for step in 0..<steps {
                let candidate = barSeconds * Double(step) / Double(steps)
                let count = near(candidate)
                let spread = judging.map { distance($0, candidate, barSeconds) }.reduce(0, +)
                if count > best.count || (count == best.count && spread < best.spread) { (best, phase) = ((count, spread), candidate) }
            }
        case .closest:
            // A second scores more the closer it is to a bar line or half bar, nothing from half a beat off, so the grid is centred on the
            // lines rather than holding them at its edge. Bar lines a half bar later score the same: of the two, they go where more seconds
            // are within a beat of one, since the intro's bars are counted from the first bar line to the first sung chord.
            let halfSeconds = beatSeconds * Double(half)
            let steps = 480 * half / bar
            var best = -1.0
            for step in 0..<steps {
                let candidate = halfSeconds * Double(step) / Double(steps)
                let score = judging.map { max(0, 1 - off($0, candidate) / closeBeats) }.reduce(0, +)
                if score > best { (best, phase) = (score, candidate) }
            }
            if half < bar, near(phase + halfSeconds) > near(phase) { phase += halfSeconds }
        }
        let placed = Fit(tempo: tempo, starts: [:], onGrid: 0, phase: phase, half: half)
        var out: [Int: Int] = [:]
        var last = -1
        for entry in seconds.keys.sorted() {
            let start = placed.beat(of: seconds[entry]!)
            guard start > last else { continue }
            out[entry] = start
            last = start
        }
        let onGrid = judging.filter { off($0, phase) <= closeBeats }.count
        let lines = judging.sorted().map { placed.beat(of: $0) }
        let gaps = zip(lines, lines.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }
        let wholeBars = gaps.filter { $0 % bar == 0 }.count * 4 >= gaps.count * 3
        return Fit(tempo: tempo, starts: out, onGrid: onGrid, wholeBars: wholeBars, phase: phase, half: half)
    }
}
