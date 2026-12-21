import Foundation

/// Song tags (PLS-330): words such as Communion, Christmas or Fast that a person or a leader puts on a song, so the Library and the setlist
/// editor can show only the songs with those tags when a date is planned. A tag is a `{tag: ...}` line in the chart, ChordPro's own
/// directive for it, so it goes wherever the chart goes: to the server with a group's song, to the person's other devices and into and
/// out of ChordPro files, with no field of its own.
public enum SongTags: Sendable {
    public static let directive = "tag"
    /// Long enough for "Good Friday" or "Kinderdienst"; a tag is a word or two, not a note.
    public static let maxLength = 30

    /// A tag as typed, made fit to keep: one line with single spaces, no braces (they would end the chart's line early), at most 30
    /// characters; nil when nothing is left.
    public static func clean(_ raw: String) -> String? {
        let words = raw.split { $0.isWhitespace || $0 == "{" || $0 == "}" }.joined(separator: " ")
        let tag = String(words.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
        return tag.isEmpty ? nil : tag
    }

    /// What two tags are compared by: "communion" and "Communion" are one tag.
    public static func key(_ tag: String) -> String { tag.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil) }

    /// `tags` with `raw` cleaned and added at the end, unless it is empty or the same tag is there already.
    public static func adding(_ raw: String, to tags: [String]) -> [String] {
        guard let tag = clean(raw), !tags.contains(where: { key($0) == key(tag) }) else { return tags }
        return tags + [tag]
    }

    /// The examples under the editor's tag field: a church group reads faith words, and a band and Just me read others.
    public static func examples(church: Bool) -> String {
        church
            ? String(localized: "Such as Communion, Christmas or Fast. The Library shows songs by tag when you plan.")
            : String(localized: "Such as Opener, Ballad or Fast. The Library shows songs by tag when you plan.")
    }
}
