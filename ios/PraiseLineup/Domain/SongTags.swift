import Foundation

/// Song tags (PLS-330): words such as Communion, Christmas or Fast that a person or a leader puts on a song, so the Library and the setlist
/// editor can show only the songs with those tags when a date is planned. A tag is a `{tag: ...}` line in the chart, ChordPro's own
/// directive for it, so it goes wherever the chart goes: to the server with a group's song, to the person's other devices and into and
/// out of ChordPro files, with no field of its own.
enum SongTags {
    static let directive = "tag"
    /// Long enough for "Good Friday" or "Kinderdienst"; a tag is a word or two, not a note.
    static let maxLength = 30

    /// A tag as typed, made fit to keep: one line with single spaces, no braces (they would end the chart's line early), at most 30
    /// characters; nil when nothing is left.
    static func clean(_ raw: String) -> String? {
        let words = raw.split { $0.isWhitespace || $0 == "{" || $0 == "}" }.joined(separator: " ")
        let tag = String(words.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
        return tag.isEmpty ? nil : tag
    }

    /// What two tags are compared by: "communion" and "Communion" are one tag.
    static func key(_ tag: String) -> String { tag.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    /// `tags` with `raw` cleaned and added at the end, unless it is empty or the same tag is there already.
    static func adding(_ raw: String, to tags: [String]) -> [String] {
        guard let tag = clean(raw), !tags.contains(where: { key($0) == key(tag) }) else { return tags }
        return tags + [tag]
    }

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

    /// The examples under the editor's tag field. Faith words appear only in a church group (VISION.md), so a band and Just me read others.
    static func examples(church: Bool) -> String {
        church ? String(localized: "Such as Communion, Christmas or Fast. The Library shows songs by tag when you plan.")
               : String(localized: "Such as Opener, Ballad or Fast. The Library shows songs by tag when you plan.")
    }
}

extension Song {
    /// The song's tags, from its chart's `{tag: ...}` lines, in the order written.
    var tags: [String] { ChordPro.tags(in: chordPro) }
}
