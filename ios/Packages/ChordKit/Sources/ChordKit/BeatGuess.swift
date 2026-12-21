import Foundation

/// A guess at how many beats each chord of a chart line is played, for a song nobody has entered beats for (PRD 6.3): one beat for each syllable
/// sung, the line scaled to whole bars, each chord landing on a bar line or the middle of a bar. The song editor shows the guess so the person can correct it; once they enter beats, those win.
public enum BeatGuess: Sendable {
    /// The beats of each chord of `line`, in the order the chords stand; empty when the line has no chord.
    /// A line with no words (chords only) plays a bar a chord. Otherwise the line plays as many whole bars as its syllables fill (at least a
    /// half bar for every chord), and the beats split between the chords by the syllables under and after each, largest remainder first, in
    /// half bars (whole bars where the bar has an odd number of beats) so a chord starts on a bar line or half way through one.
    public static func beats(for line: ChartLineModel, beatsPerBar: Int) -> [Int] {
        let bar = max(beatsPerBar, 1)
        let weights = syllables(under: line)
        guard !weights.isEmpty else { return [] }
        guard weights.contains(where: { $0 > 0 }) else { return Array(repeating: bar, count: weights.count) }
        let weight = weights.map { max($0, 1) }
        let total = weight.reduce(0, +)
        let unit = unitBeats(bar)
        let perBar = bar / unit
        let bars = max((total + bar - 1) / bar, (weights.count + perBar - 1) / perBar)
        return split(bars * perBar, by: weight).map { $0 * unit }
    }

    /// The beats a sung line with no chord plays: its syllables scaled to whole bars, at least one bar; 0 when it has no words.
    public static func beats(ofChordlessLine line: ChartLineModel, beatsPerBar: Int) -> Int {
        let bar = max(beatsPerBar, 1)
        let n = syllables(in: line.lyrics, endsWord: true)
        return n == 0 ? 0 : (n + bar - 1) / bar * bar
    }

    /// The smallest stretch a chord is guessed to hold: half a bar, or a whole bar when it does not split in whole beats.
    private static func unitBeats(_ bar: Int) -> Int { bar % 2 == 0 && bar >= 4 ? bar / 2 : bar }

    /// The syllables sung from each chord up to the next one; text before the first chord counts for the first.
    static func syllables(under line: ChartLineModel) -> [Int] {
        var counts: [Int] = []
        var lead = 0
        for (i, segment) in line.segments.enumerated() {
            let last = i == line.segments.count - 1
            let n = syllables(in: segment.text, endsWord: last || !(segment.text.last?.isLetter ?? false))
            if segment.chord != nil { counts.append(n) } else if counts.isEmpty { lead += n } else { counts[counts.count - 1] += n }
        }
        if !counts.isEmpty { counts[0] += lead }
        return counts
    }

    /// English syllables of a stretch of lyrics: a group of vowels is one, a silent final "e" (not "-le") and a final "-ed" after a
    /// consonant other than t or d add none, and a word with letters has at least one. `endsWord` is false when a chord cuts the word's end off.
    static func syllables(in text: String, endsWord: Bool) -> Int {
        let words = text.lowercased().split { !$0.isLetter && $0 != "'" }
        var total = 0
        for (i, word) in words.enumerated() {
            let letters = Array(word.filter(\.isLetter))
            var count = 0
            var inVowels = false
            for c in letters {
                let vowel = "aeiouy".contains(c)
                if vowel && !inVowels { count += 1 }
                inVowels = vowel
            }
            let finishes = endsWord || i < words.count - 1
            if finishes, count > 1, letters.count >= 3 {
                let end = letters[letters.count - 1]
                let before = letters[letters.count - 2]
                let earlier = letters[letters.count - 3]
                if end == "e", !"aeiouyl".contains(before) { count -= 1 } else if end == "d", before == "e", !"aeiouytd".contains(earlier) { count -= 1 }
            }
            total += max(count, letters.isEmpty ? 0 : 1)
        }
        return total
    }

    /// `total` split in whole numbers proportional to `weights`, each at least 1.
    private static func split(_ total: Int, by weights: [Int]) -> [Int] {
        let sum = weights.reduce(0, +)
        var out = weights.map { max(1, $0 * total / sum) }
        // Ties go to the chord with fewer syllables, so a long phrase does not take every spare beat.
        let order = weights.indices.sorted {
            let a = (weights[$0] * total) % sum
            let b = (weights[$1] * total) % sum
            return a != b ? a > b : weights[$0] < weights[$1]
        }
        var i = 0
        while out.reduce(0, +) < total {
            out[order[i % order.count]] += 1
            i += 1
        }
        i = 0
        while out.reduce(0, +) > total, i < 1000 {
            let big = out.indices.max { out[$0] < out[$1] }!
            if out[big] > 1 { out[big] -= 1 }
            i += 1
        }
        return out
    }
}
