import Foundation

public enum ChordMarkKind: Hashable, Codable, Sendable {
    case hide
    case strike
    /// The chord played instead, written in the song's key.
    case play(String)
    /// A chord this person added over a word (PLS-171). Only the chart's drawing carries it, a ChordMark never does.
    case added
}
