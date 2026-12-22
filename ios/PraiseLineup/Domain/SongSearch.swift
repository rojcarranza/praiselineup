import ChordKit
import Foundation

/// The one rule every song search follows, in Library, Add from library, the editor's tag list and the Songbook picker: a query finds a song
/// when its title or writers hold it, ignoring case and whether an accent is one character or two (no accent or punctuation is dropped), or when the query is a key
/// name of one or two characters and it is the song's key. `SongsReadModel` searches the folded text of every song by bytes with this rule;
/// `matches` is the same rule for a short list that holds no model.
enum SongSearch {
    /// Case folded and composed, so "é" typed as one character finds a title that stores it as "e" and an accent (a Mac file name, Hangul),
    /// which a byte search would otherwise miss.
    nonisolated static func fold(_ text: String) -> String {
        text.folding(options: .caseInsensitive, locale: .current).precomposedStringWithCanonicalMapping
    }

    /// Title and writers on two lines, so a search of one line never matches across the two.
    nonisolated static func text(of song: Song) -> String { fold(song.title + "\n" + song.artist) }

    /// The query as a search reads it: spaces at its ends dropped.
    nonisolated static func trimmed(_ query: String) -> String { query.trimmingCharacters(in: .whitespaces) }

    /// The key a short query names, which finds the songs in that key whatever their words say; nil for a query of more than two characters.
    nonisolated static func key(named query: String) -> String? { query.count <= 2 ? KeyNames.normalized(query) : nil }

    /// Whether the song answers the query. An empty query answers every song.
    nonisolated static func matches(_ song: Song, query: String) -> Bool {
        let q = trimmed(query)
        guard !q.isEmpty else { return true }
        return text(of: song).contains(fold(q)) || song.key == key(named: q)
    }
}
