import ChordKit
import Foundation

extension SongTags {
    /// Every tag on these songs once, in alphabetical order, spelled as the first song that has it spells it.
    static func all(in songs: [Song]) -> [String] {
        var seen: [String: String] = [:]
        for song in songs { for tag in song.tags where seen[key(tag)] == nil { seen[key(tag)] = tag } }
        return seen.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Whether the song has every picked tag, the picked tags given by their `key`. No pick matches every song.
    static func matches(_ song: Song, picked: Set<String>) -> Bool {
        guard !picked.isEmpty else { return true }
        return picked.isSubset(of: Set(song.tags.map(key)))
    }
}
