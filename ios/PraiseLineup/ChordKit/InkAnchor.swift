import Foundation

/// One chord-and-syllable piece of a chart line: the unit a stroke attaches to.
struct InkAnchor: Hashable, Codable {
    /// The section in the song's chart, counted after repeats are folded away ("Chorus again"), which no layout changes.
    var section: Int
    /// The line in that section.
    var line: Int
    /// The segment of the line: a chord with the words up to the next chord.
    var segment: Int
}
