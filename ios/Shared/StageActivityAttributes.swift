import ActivityKit
import Foundation

/// The Live Activity that shows what a running setlist plays now and next on the Lock Screen and in the Dynamic Island (PRD 6.3).
/// The app starts it when stage mode opens, updates it on each song change and ends it when stage mode closes; the widget only draws it.
struct StageActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The song being played, and its key as this person plays it.
        var title: String
        var key: String
        /// The song after it, or nil on the last song.
        var nextTitle: String?
        var nextKey: String?
        /// This song's place in the setlist, from 1.
        var number: Int
        var count: Int
    }

    /// The group's name, or the setlist's name for a Just me player.
    var groupName: String

    /// The state for song `index` of `songs`, each a title and the key shown for it; nil when `index` is outside the list.
    static func state(songs: [(title: String, key: String)], index: Int) -> ContentState? {
        guard songs.indices.contains(index) else { return nil }
        let next = songs.indices.contains(index + 1) ? songs[index + 1] : nil
        return ContentState(title: songs[index].title, key: songs[index].key, nextTitle: next?.title, nextKey: next?.key,
                            number: index + 1, count: songs.count)
    }
}
