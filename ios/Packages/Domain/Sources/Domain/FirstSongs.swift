import Foundation

/// A new player's first songs (PLS-923): a new start lists no Songbook songs, and the person picks the ones they want from the Songbook or
/// adds their own. It is how every new Just me player starts, with no feature switch (PLS-1074); an install whose Songbook switch
/// is already set keeps its lists.
public enum FirstSongs: Sendable {
    /// The picks after the picker's Add: songs picked before keep their place, newly ticked ones follow in the order they are listed,
    /// and unticked ones go.
    public static func picks(_ earlier: [String], ticked: Set<String>, listed: [String]) -> [String] {
        let kept = earlier.filter(ticked.contains)
        let known = Set(kept)
        return kept + listed.filter { ticked.contains($0) && !known.contains($0) }
    }
}
