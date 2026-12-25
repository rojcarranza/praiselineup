import ChordKit
import Domain
import Foundation

/// What a chord page, a link or some text gave the share panel (PLS-649): the page's own title and address, any text the person selected,
/// every block of preformatted text on it (where chord sites put the song), the page's whole text as a last resort, and the song details
/// (schema.org) it carries. `SharePage.js` collects it in Safari, or in a hidden web view for the link Chrome hands over.
/// Nothing here touches the network or a screen, so the app's own tests read saved pages with it.
struct SharedPage: Equatable {
    struct Block: Equatable {
        var text: String
        /// The key the page states for the block, such as the `data-key` of the box it sits in.
        var key: String?
    }

    var title = ""
    var url = ""
    var selection = ""
    var blocks: [Block] = []
    var bodyText = ""
    var schemaName = ""
    var schemaArtist = ""
    /// Text shared from an app that is not a browser: read as the song editor reads pasted text.
    var sharedText: String?

    init() {}

    init(sharedText: String) { self.sharedText = sharedText }

    /// The page as `SharePage.js` hands it over: a dictionary of strings, a list of blocks and the schema.org details.
    init(javaScript values: [String: Any]) {
        title = values["title"] as? String ?? ""
        url = values["url"] as? String ?? ""
        selection = values["selection"] as? String ?? ""
        bodyText = values["bodyText"] as? String ?? ""
        blocks = (values["blocks"] as? [[String: Any]] ?? []).compactMap { block in
            guard let text = block["text"] as? String else { return nil }
            return Block(text: text, key: (block["key"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        }
        let schema = values["schema"] as? [String: Any]
        schemaName = schema?["name"] as? String ?? ""
        schemaArtist = schema?["artist"] as? String ?? ""
    }

    /// The same, from the JSON a hidden web view returns.
    init?(json: String) {
        guard let data = json.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        self.init(javaScript: values)
    }

    // MARK: Which text is the song

    /// Lines that carry chords: a line of chord names alone, or ChordPro's `[G]` marks in the words.
    static func chordLineCount(_ text: String) -> Int {
        text.components(separatedBy: .newlines).reduce(0) { count, line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !ChordsAboveWords.isLabel(trimmed) else { return count }
            let carries = ChordsAboveWords.isChordLine(trimmed) || ChordPro.parseLine(trimmed).contains { $0.chord != nil }
            return count + (carries ? 1 : 0)
        }
    }

    /// The text to read and the key its box states. A selection beats the page; otherwise the block with the most chord lines wins, so menus,
    /// related songs and a copy of the words with no chords stay out. Nil when nothing carries a chord.
    var source: (text: String, key: String?)? {
        if let sharedText { return Self.chordLineCount(sharedText) > 0 ? (sharedText, nil) : nil }
        if !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Self.chordLineCount(selection) > 0 ? (selection, nil) : nil }
        // The page's whole text holds every block and whatever else has a chord on it (a key picker, a list of chords used), so it never beats a
        // block: it is read only when no block carries a chord.
        let scored = blocks.map { (text: $0.text, key: $0.key, lines: Self.chordLineCount($0.text)) }
        if let best = scored.max(by: { $0.lines < $1.lines }), best.lines > 0 { return (best.text, best.key) }
        return Self.chordLineCount(bodyText) > 0 ? (bodyText, nil) : nil
    }

    // MARK: Title, artist and key

    /// "Way Maker - Leeland/ Sinach" is a song and who made it. A site's name, "chords" and "lyrics" are left off. A title that does not split
    /// takes the song details the page carries, when it has them.
    var titleAndArtist: (title: String, artist: String) {
        var heading = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let at = heading.range(of: " @ ") { heading = String(heading[..<at.lowerBound]) }
        let host = URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "").lowercased()
        var parts = [heading]
        for separator in [" - ", " – ", " — ", " | "] where heading.contains(separator) {
            parts = heading.components(separatedBy: separator)
            break
        }
        // "Way Maker Chords by Leeland" names the artist after "by"; "Saved by Grace" is a title that holds the word.
        if parts.count == 1, let by = heading.range(of: " by ", options: .caseInsensitive),
            ["chords", "lyrics", "chord chart", "chord sheet", "chords and lyrics", "chords & lyrics"].contains(where: {
                heading[..<by.lowerBound].lowercased().hasSuffix($0)
            })
        {
            parts = [String(heading[..<by.lowerBound]), String(heading[by.upperBound...])]
        }
        // "Song - Artist | site.com": the site's name hangs on the last part, so a bar ends the part too.
        parts = parts.flatMap { $0.components(separatedBy: " | ") }
        parts = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { part in
            let lower = part.lowercased()
            return !part.isEmpty && !(host.map { lower == $0 || lower.contains($0) } ?? false)
                && ![".com", ".org", ".net", ".io", ".co"].contains { lower.hasSuffix($0) }
        }
        var song = Self.withoutWords(parts.first ?? "")
        var artist = parts.count > 1 ? parts[1] : ""
        if artist.isEmpty, !schemaArtist.isEmpty, !schemaName.isEmpty { artist = schemaArtist }
        if song.isEmpty { song = schemaName.trimmingCharacters(in: .whitespacesAndNewlines) }
        if song.isEmpty { song = host ?? "" }
        return (song, artist)
    }

    /// "Way Maker Chords" is "Way Maker".
    private static func withoutWords(_ title: String) -> String {
        var t = title
        for tail in [" chords and lyrics", " chords & lyrics", " lyrics and chords", " chords", " lyrics", " chord chart", " chord sheet"]
        where t.lowercased().hasSuffix(tail) {
            t = String(t.dropLast(tail.count))
        }
        for head in ["chords for ", "chords of ", "chords to "] where t.lowercased().hasPrefix(head) { t = String(t.dropFirst(head.count)) }
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static let keyPattern = try! NSRegularExpression(pattern: #"^[A-G][#b♯♭]?m?$"#)

    /// A key a page states, such as `E` or `F#m`; nil for anything else.
    static func writtenKey(_ raw: String?) -> String? {
        guard let key = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty,
            keyPattern.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) != nil
        else { return nil }
        return key
    }

    // MARK: The song

    /// Strips what would end a ChordPro directive early.
    private static func directiveValue(_ raw: String) -> String {
        raw.components(separatedBy: CharacterSet(charactersIn: "{}\r\n")).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// The song a complete chord chart on this page makes, the share panel's reading (`SharePanelModel.start`): nil when no text carries a chord or
    /// the chart is missing what a song needs.
    var song: Song? {
        guard let candidate = candidate(), candidate.isComplete else { return nil }
        return candidate.song
    }

    /// The song this page makes, read as the song editor reads pasted text: the title, artist and key the page states are written in as ChordPro
    /// directives first, so the shared reader (`SongImport.textCandidate`) takes the rest. Nil when no text carries a chord.
    func candidate() -> ImportCandidate? {
        guard let source else { return nil }
        // Shared text is read as it comes: its own first line, or its directives, say what it is.
        guard sharedText == nil else {
            return SongImport.textCandidate(url: URL(fileURLWithPath: "Shared song"), kind: .chordPro, text: source.text, emptyProblem: "")
        }
        let (title, artist) = titleAndArtist
        // What the block already says for itself stays: the page's own title, artist and key are written in only where the block has none.
        let lines = source.text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func declares(_ names: [String]) -> Bool { lines.contains { line in names.contains { line.hasPrefix("{\($0):") } } }
        var head: [String] = []
        if !title.isEmpty, !declares(["title", "t"]) { head.append("{title: \(Self.directiveValue(title))}") }
        if !artist.isEmpty, !declares(["artist", "a"]) { head.append("{artist: \(Self.directiveValue(artist))}") }
        if let key = Self.writtenKey(source.key), !declares(["key"]) { head.append("{key: \(key)}") }
        let text = head.isEmpty ? source.text : head.joined(separator: "\n") + "\n\n" + source.text
        return SongImport.textCandidate(url: URL(fileURLWithPath: "Shared song"), kind: .chordPro, text: text, emptyProblem: "")
    }
}
