import ChordKit
import Foundation
import Synchronization

/// A song's chart as something was saved against it: what its key was called then, which chords it had, and its text. A key saved on a song,
/// such as the one a drawing was made in, counts its half steps from the name of the song's key. When a leader corrects only that name, the
/// chart shows the same chords under another key name, and `key(_:on:)` answers which. A drawing's place counts the chart's lines and
/// words, which a leader can add to, take away and move; `words(on:)` answers where each of them went.
public struct KeyedChart: Hashable, Sendable {
    /// The song's key as it was called then.
    public var key: String
    /// How many of the chart's chords stand on each of the 12 notes, from C.
    public var roots: [Int]
    /// The chart's text. nil in what an app from before it was kept saved or sent, and for a song of the licensed catalog, which nobody in a
    /// group may copy and no leader can change.
    public var chordPro: String?

    public init(_ song: Song) {
        key = song.key
        chordPro = song.keptChart
        roots = Array(repeating: 0, count: 12)
        for chord in song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord) {
            guard let root = Chord.parse(chord.trimmingCharacters(in: CharacterSet(charactersIn: "()")))?.root else { continue }
            roots[root.pitchClass] += 1
        }
    }

    /// The name `saved` goes by on the song as it is now, so that it plays the chords it played when it was saved. While the song's key has
    /// the tonic it had then, that is the same name, whatever a leader did to the chords. It keeps its own mode, which a chart reads in the
    /// song's (`KeyNames.inMode`).
    public func key(_ saved: String, on now: KeyedChart) -> String {
        guard KeyNames.index(of: key) != KeyNames.index(of: now.key) else { return saved }
        let corrected = KeyNames.index(of: now.key) - KeyNames.index(of: key) - moved(to: now)
        return KeyNames.shifted(saved, by: corrected)
    }

    /// Where each word of this chart is on the song as it is now; nil when the chart is the same, or its text is not known.
    public func words(on song: Song) -> ChartWordMap? {
        chordPro.flatMap(song.change(since:))?.words
    }

    /// How many half steps the chart's own chords moved: the move that brings the most chords onto the ones there now, since a leader can
    /// change some chords in the same save. Where several do so equally well, chords that stayed come first, then chords that moved with the key.
    private func moved(to now: KeyedChart) -> Int {
        let withKey = (KeyNames.index(of: now.key) - KeyNames.index(of: key) + 12) % 12
        var best = (steps: 0, kept: kept(movedBy: 0, on: now))
        for steps in [withKey] + Array(1..<12) {
            let kept = kept(movedBy: steps, on: now)
            if kept > best.kept { best = (steps, kept) }
        }
        return best.steps
    }

    private func kept(movedBy steps: Int, on now: KeyedChart) -> Int {
        roots.indices.reduce(0) { $0 + min(roots[$1], now.roots[($1 + steps) % 12]) }
    }
}

extension KeyedChart: Codable {
    private enum CodingKeys: String, CodingKey { case key, roots, chordPro }

    /// Another phone's note brings this, so counts that cannot be read as 12 numbers of chords are none rather than a crash later, and a text
    /// that cannot be read is not known.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        let counts = (try? c.decode([Int].self, forKey: .roots)) ?? []
        roots = counts.count == 12 && counts.allSatisfy { (0...100_000).contains($0) } ? counts : Array(repeating: 0, count: 12)
        chordPro = try? c.decodeIfPresent(String.self, forKey: .chordPro)
    }
}

/// A change of a song's chart: its sections as something was put on them, and where each of their words is on the chart as it is now.
public struct ChartChange: Sendable {
    let sections: [ChartSectionModel]
    let words: ChartWordMap
}

extension Song {
    /// The chart's text as something put on it keeps it; nil for a song of the licensed catalog, which nobody in a group may copy.
    public var keptChart: String? { isCatalog ? nil : chordPro }

    /// How the chart changed since it read `chart`; nil when it is the same.
    func change(since chart: String) -> ChartChange? { chart == chordPro ? nil : ChartChanges.lately.change(from: chart, to: self) }
}

/// The changes between two charts that were asked for lately. Every screen that shows a drawing or a person's own chords asks each time it is
/// drawn, and a map takes longer to make than a page has.
private final class ChartChanges: Sendable {
    static let lately = ChartChanges()

    private struct Charts: Hashable {
        var old: String
        var new: String
        var beatsPerBar: Int
    }

    private static let limit = 64
    private let made = Mutex<[Charts: ChartChange]>([:])

    func change(from old: String, to song: Song) -> ChartChange {
        let charts = Charts(old: old, new: song.chordPro, beatsPerBar: song.beatsPerBar)
        if let change = made.withLock({ $0[charts] }) { return change }
        let sections = ChordPro.parse(old).sections
        let change = ChartChange(sections: sections, words: ChartWordMap(from: sections, to: song.chart.sections, beatsPerBar: song.beatsPerBar))
        made.withLock { made in
            if made.count >= Self.limit { made = [:] }
            made[charts] = change
        }
        return change
    }
}
