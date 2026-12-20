import Foundation

/// One sung part of a recording the player bar jumps to (PLS-786 piece 2): a section of the chart and the second the recording starts singing it.
struct SongPart: Equatable, Identifiable {
    /// Its place in sung order, so a chorus sung three times is three parts.
    var id: Int
    /// The section's index among the sections the parts were made from (the chart as written).
    var section: Int
    var name: String
    var second: TimeInterval
}

/// The parts of a chart in the order a recording sings them, from the recording's timed lyrics and the same three-words-in-a-row matching that times the chords
/// (`ChordTiming.trustedSeconds`). Only sung seconds seek the recording: nothing here lights the chart with the sound.
enum SongParts {
    /// A section counts as found only when its own opening is matched: a section known by a later line alone could start well before the second it names.
    private static func opens(_ range: Range<Int>, at words: [Int]) -> Bool {
        guard let first = words.min() else { return false }
        return first < range.lowerBound + max(2, range.count / 3)
    }

    /// `order` is the play order the chart says, when it has one. Empty when the lyrics match no section, which leaves the bar with only its position bar.
    /// The chart is read in the order its sections are first played, or else first sung, as `ChordTiming.plan` reads it: a chart that writes the
    /// chorus after both verses is sung verse, chorus, verse, and matching it in the written order would give the chorus the second time it is sung.
    static func parts(sections: [ChartSectionModel], beatsPerBar: Int, lyrics: TimedLyrics, order: [String]? = nil) -> [SongPart] {
        let bar = max(beatsPerBar, 1)
        let existing = sections.fitting(order)
        let sequence: [Int]
        if let existing {
            sequence = sections.firstPlayed(in: existing)
        } else {
            let written = ChordTiming.chartWords(of: sections, beatsPerBar: bar)
            sequence =
                (ChordTiming.isOrderable(sections)
                    ? ChordTiming.sungOrder(sections: sections, wordRanges: written.ranges, chart: written.words, sung: lyrics.words) : nil)
                ?? Array(sections.indices)
        }
        let played = sequence.map { sections[$0] }
        let (chart, _, ranges) = ChordTiming.chartWords(of: played, beatsPerBar: bar)
        let allSung = lyrics.words
        // The words a section is sung again with are read as its later times, and left out when matching the first.
        let passes =
            existing != nil || ChordTiming.isOrderable(played) ? ChordTiming.laterPasses(sections: played, wordRanges: ranges, chart: chart, sung: allSung) : []
        var skipped = Set<Int>()
        for pass in passes { skipped.formUnion(pass.from..<(pass.from + pass.count)) }
        let sung = allSung.indices.filter { !skipped.contains($0) }.map { allSung[$0] }
        let seconds = ChordTiming.trustedSeconds(chart: chart, sung: sung)
        var found: [(section: Int, second: TimeInterval)] = []
        for (s, range) in ranges {
            let matched = range.filter { seconds[$0] != nil }
            guard opens(range, at: matched), let second = matched.compactMap({ seconds[$0] }).min() else { continue }
            found.append((sequence[s], second))
        }
        for group in ChordTiming.passGroups(passes, in: allSung) { found.append((sequence[group.section], group.second)) }
        return found.sorted { $0.second < $1.second }.enumerated().map { index, part in
            SongPart(id: index, section: part.section, name: sections[part.section].label ?? String(localized: "Part \(part.section + 1)"), second: part.second)
        }
    }
}

/// Where the lyrics of the recording that plays come from: LRCLIB. A test launch with `-plState parts=demo` reads the three verses of "Amazing Grace"
/// from here instead, so the buttons can be seen and tapped with no network.
enum SongPartsSource {
    /// Set once at start-up from the launch state (`AppDependencies`).
    nonisolated(unsafe) static var showsDemoLyrics = false

    static func lyrics(for recording: LRCLib.Recording) async throws -> TimedLyrics {
        if showsDemoLyrics, let demo = TimedLyrics(lrc: demoLRC) { return demo }
        return try await LRCLib.lyrics(for: recording)
    }

    static let demoLRC = """
        [00:10.00]Amazing grace, how sweet the sound
        [00:16.00]That saved a wretch like me
        [00:22.00]I once was lost, but now am found
        [00:28.00]Was blind, but now I see
        [00:40.00]'Twas grace that taught my heart to fear
        [00:46.00]And grace my fears relieved
        [00:52.00]How precious did that grace appear
        [00:58.00]The hour I first believed
        [01:10.00]Through many dangers, toils and snares
        [01:16.00]I have already come
        [01:22.00]'Tis grace hath brought me safe thus far
        [01:28.00]And grace will lead me home
        """
}
