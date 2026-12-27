import ChordKit
import Foundation

/// Tells a corrected key name from a key change. Both give a song's key another name, but a correction leaves the chart's chords where they are,
/// so whatever counts from that name (a planned date's key, a person's own key) takes the correction along to keep its chords (PRD 6.1 D).
public enum KeyCorrection {
    /// How many half steps the name of the song's key was corrected by between two copies of a song, from 0 to 11. 0 where the tonic is the same,
    /// "G" to "Gm" included, which a planned key follows by itself (`KeyNames.inMode`). nil where the chords moved with the key, or so few stayed
    /// that the chart was written anew: that is another key.
    public static func steps(from old: Song, to new: Song) -> Int? {
        let steps = (KeyNames.index(of: new.key) - KeyNames.index(of: old.key) + 12) % 12
        guard steps != 0, old.chordPro != new.chordPro else { return steps }
        let before = roots(of: old)
        let after = roots(of: new)
        if before.isEmpty || after.isEmpty { return steps }
        // A save can correct the name and a few chords at once, so the larger part of the chart decides.
        return inCommon(before, after) > inCommon(before.map { ($0 + steps) % 12 }, after) ? steps : nil
    }

    /// The pitch class of each chord's root in the order the chart writes them, and of the bass where only the bass moves.
    private static func roots(of song: Song) -> [Int] {
        song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord).compactMap { chord in
            (Chord.parse(chord)?.root ?? Chord.bassOnly(chord))?.pitchClass
        }
    }

    /// How many of the chords stand in both charts in the same order.
    private static func inCommon(_ before: [Int], _ after: [Int]) -> Int { after.count - after.difference(from: before).insertions.count }
}
