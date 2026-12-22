import ChordKit
import Foundation

extension SongTags {
    /// Every tag on these songs once, in alphabetical order, spelled as the first song that has it spells it.
    static func all(in songs: [Song]) -> [String] { all(tagsOf: songs.lazy.map(\.tags)) }

    /// The same list from each song's tags, for a caller that holds them apart from the songs.
    static func all<Lists: Sequence>(tagsOf lists: Lists) -> [String] where Lists.Element == [String] {
        var seen: [String: String] = [:]
        for tags in lists { for tag in tags where seen[key(tag)] == nil { seen[key(tag)] = tag } }
        return seen.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Whether the song has every picked tag, the picked tags given by their `key`. No pick matches every song.
    static func matches(_ song: Song, picked: Set<String>) -> Bool {
        guard !picked.isEmpty else { return true }
        return picked.isSubset(of: Set(song.tags.map(key)))
    }
}
