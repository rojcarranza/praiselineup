import ChordKit
import Domain
import Foundation

/// What a song says, one fact a line, so two songs can be compared and a difference named: each header line, singer's key and tag, the order,
/// and for each section its name, notes, words and chords, each chord by the word it stands over.
public struct SongFacts: Equatable, Sendable {
    public private(set) var facts: [String] = []

    /// What the form was made with. The names it was given are written here as they are, never through the app's readers.
    public init(_ form: SongForm) {
        for header in form.headers.sorted(by: { $0.name < $1.name }) { facts.append("\(header.name): \(Self.plain(header.value))") }
        for singer in form.singers { facts.append("singer \(singer.name): \(singer.shown)") }
        facts += form.tags.map { "tag \($0)" }
        if let order = form.order { facts.append("order \(order.joined(separator: "; "))") }
        for section in form.sections {
            facts.append("section \(section.repeatOf.map { "\($0) again" } ?? section.label ?? "")")
            facts += section.notes.map { "note \($0)" }
            for line in section.lines {
                add(line.pieces.map { ($0.chord, $0.text) }, beats: line.beats)
                facts += line.notes.map { "note \($0)" }
            }
        }
    }

    /// What a chart the app read says. Notes the app joined at one place are counted one by one.
    public init(_ chart: ChordProSong) {
        for (name, value) in chart.meta.sorted(by: { $0.key < $1.key }) { facts.append("\(name): \(Self.plain(value))") }
        for singer in chart.singerKeys { facts.append("singer \(singer.name): \(singer.key)") }
        facts += chart.tags.map { "tag \($0)" }
        if let order = chart.order { facts.append("order \(order.joined(separator: "; "))") }
        for section in chart.sections {
            facts.append("section \(section.repeatOf.map { "\($0) again" } ?? section.label ?? "")")
            facts += Self.notes(section.note)
            for line in section.lines {
                add(line.segments.map { ($0.chord, $0.text) }, beats: line.beats)
                facts += Self.notes(line.note)
            }
        }
    }

    /// The first facts of these that `other` lacks and the first it has besides, for a failure's one line; nil when the two say the same.
    public func difference(from other: SongFacts) -> String? {
        guard self != other else { return nil }
        let change = other.facts.difference(from: facts)
        func said(_ changes: [CollectionDifference<String>.Change]) -> String {
            changes.prefix(3).map { change in
                switch change {
                case .insert(_, let fact, _), .remove(_, let fact, _): "“\(fact)”"
                }
            }.joined(separator: ", ")
        }
        return "lost \(said(change.removals)), has \(said(change.insertions)) instead"
    }

    public func keeping(headers names: Set<String>) -> SongFacts {
        var kept = self
        kept.facts = facts.filter { fact in
            guard let name = SongForm.headerNames.first(where: { fact.hasPrefix($0 + ": ") }) else { return true }
            return names.contains(name)
        }
        return kept
    }

    private mutating func add(_ pieces: [(chord: String?, text: String)], beats: [Int]?) {
        // The spaces between words say nothing, and a sheet that prints a chord past the last word adds some.
        var line = ""
        for piece in pieces {
            if let chord = piece.chord { line += "[\(Self.plain(chord))]" }
            line += piece.text
        }
        line = line.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacingOccurrences(of: " [", with: "[")
        facts.append("line \(line)")
        if let beats { facts.append("beats \(beats.map(String.init).joined(separator: " "))") }
    }

    private static func notes(_ joined: String?) -> [String] { joined?.components(separatedBy: " · ").map { "note \($0)" } ?? [] }

    /// "F♯" and "F#" are one name.
    static func plain(_ name: String) -> String { name.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b") }
}
