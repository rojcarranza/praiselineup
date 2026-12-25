import ChordKit
import Foundation

extension SongTags {
    /// Every tag on these songs once, in alphabetical order, spelled as the first song that has it spells it, from each song's tags.
    public static func all<Lists: Sequence>(tagsOf lists: Lists) -> [String] where Lists.Element == [String] {
        var seen: [String: String] = [:]
        for tags in lists { for tag in tags where seen[key(tag)] == nil { seen[key(tag)] = tag } }
        return seen.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Whether a song whose tags have these `key`s has every picked tag, the picked tags given by their `key`. No pick matches every song.
    public static func matches(keys: Set<String>, picked: Set<String>) -> Bool { picked.isSubset(of: keys) }
}
