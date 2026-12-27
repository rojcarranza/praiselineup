import Foundation

/// What a chart's own lines say of who wrote the song and who holds its rights. nil where the chart says nothing.
public struct ChartCredits: Hashable, Sendable {
    public var artist: String?
    public var composer: String?
    public var lyricist: String?
    public var copyright: String?
    public var ccli: String?

    public init(artist: String? = nil, composer: String? = nil, lyricist: String? = nil, copyright: String? = nil, ccli: String? = nil) {
        self.artist = artist
        self.composer = composer
        self.lyricist = lyricist
        self.copyright = copyright
        self.ccli = ccli
    }

    /// The credits of a chart already read (`ChordProSong.meta`).
    public init(meta: [String: String]) {
        self.init(artist: meta["artist"], composer: meta["composer"], lyricist: meta["lyricist"], copyright: meta["copyright"], ccli: meta["ccli"])
    }

    /// The lines that say this, in the order `ChordPro.write` puts them. Each stays on one line: a pasted copyright notice with a line break
    /// in it would otherwise end up in the words of the song.
    public var directives: [String] {
        [("artist", artist), ("composer", composer), ("lyricist", lyricist), ("copyright", copyright), ("ccli", ccli)]
            .compactMap { name, value in value.map { "{\(name): \($0.split(whereSeparator: \.isNewline).joined(separator: " "))}" } }
    }
}

extension ChordPro {
    /// The credits a file may name on several lines, and what stands between them once they are read as one.
    private static let joinedCredits = ["artist": ", ", "composer": ", ", "lyricist": ", ", "copyright": " | "]
    private static let creditKeys = Set(joinedCredits.keys).union(["ccli"])

    /// Takes one directive's value into a chart's meta: writers and copyright lines add up, and any other directive's last line is the one read.
    static func take(_ value: String, for key: String, into meta: inout [String: String]) {
        guard creditKeys.contains(key) else {
            meta[key] = value
            return
        }
        // An empty line names nobody, so it never hides the credit another line gives.
        guard !value.isEmpty else { return }
        guard let separator = joinedCredits[key], let held = meta[key] else {
            meta[key] = value
            return
        }
        if !(separator + held + separator).contains(separator + value + separator) { meta[key] = held + separator + value }
    }

    /// The credits of a chart, read from their own lines alone: every song asks this whenever it is made, and parsing whole charts for it
    /// would slow the launch of a large library. The same words as `parse` reads.
    public static func credits(in text: String) -> ChartCredits {
        guard mayNameCredits(text) else { return ChartCredits() }
        var meta: [String: String] = [:]
        for raw in rawLines(text).lines {
            guard let found = directive(raw), let key = metaDirectives[found.name], creditKeys.contains(key), let arg = found.arg else { continue }
            take(arg, for: key, into: &meta)
        }
        return ChartCredits(meta: meta)
    }

    /// Whether some `{` of the text could open a credit line, by its bytes. A name in anything but plain letters counts as one, since
    /// `directive` trims and lower-cases letters of every script.
    private static func mayNameCredits(_ text: String) -> Bool {
        let names = [Array("artist".utf8), Array("composer".utf8), Array("lyricist".utf8), Array("copyright".utf8), Array("ccli".utf8), Array("meta".utf8)]
        var text = text
        return text.withUTF8 { bytes in
            var at = 0
            while at < bytes.count {
                guard bytes[at] == UInt8(ascii: "{") else {
                    at += 1
                    continue
                }
                at += 1
                while at < bytes.count, bytes[at] == UInt8(ascii: " ") || bytes[at] == UInt8(ascii: "\t") { at += 1 }
                if at < bytes.count, bytes[at] >= 0x80 { return true }
                for name in names where at + name.count <= bytes.count {
                    if name.indices.allSatisfy({ bytes[at + $0] | 0x20 == name[$0] || bytes[at + $0] >= 0x80 }) { return true }
                }
            }
            return false
        }
    }

    /// `text` with its credit lines replaced by the ones that say `credits`, and nothing else changed. They stand where the first one stood,
    /// or right after the title.
    public static func settingCredits(in text: String, to credits: ChartCredits) -> String {
        var (raws, separators) = rawLines(text)
        let lineBreak = separators.first ?? "\n"
        func name(_ raw: String) -> String? { directive(raw).flatMap { metaDirectives[$0.name] } }
        let first = raws.firstIndex { name($0).map(creditKeys.contains) == true }
        for at in raws.indices.reversed() where name(raws[at]).map(creditKeys.contains) == true {
            raws.remove(at: at)
            // A line takes its own break with it, or the one before it when it ends the text.
            if separators.indices.contains(at) { separators.remove(at: at) } else if at > 0 { separators.remove(at: at - 1) }
        }
        var at = first ?? raws.prefix { ["title", "subtitle"].contains(name($0)) }.count
        for line in credits.directives {
            // The text's only line went, so this one takes its place.
            if raws.isEmpty {
                raws.append(line)
            } else {
                raws.insert(line, at: min(at, raws.count))
                separators.insert(lineBreak, at: min(at, separators.count))
            }
            at += 1
        }
        return joining(raws, separators)
    }
}
