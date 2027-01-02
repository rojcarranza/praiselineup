import ChordKit
import Foundation

// A person's own marks on the team's chart (PLS-112): a chord hidden, struck through or played as another chord, for them alone. A
// mark is addressed like ink, by section, line and segment, and keeps the chord and the word it was made on, so the chart can find it
// again when the team changes a line, and drop it, with a word to the person, when its chord is gone. Chords are kept as the team
// writes them, in the song's key, and move with the key and the capo as the chart does. Marks travel with the song's prefs.

public struct ChordMark: Hashable, Codable, Sendable {
    public var anchor: InkAnchor
    /// The team's chord as written in the chart.
    public var chord: String
    /// The words under it, without the spaces around them.
    public var word: String
    public var kind: ChordMarkKind

    public init(anchor: InkAnchor, chord: String, word: String, kind: ChordMarkKind) {
        self.anchor = anchor
        self.chord = chord
        self.word = word
        self.kind = kind
    }

    // The server's shape, used on the device too: sectionIndex, lineIndex, segmentIndex, chord, word, action (hide, strike or swap) and swapTo.
    private enum CodingKeys: String, CodingKey { case sectionIndex, lineIndex, segmentIndex, chord, word, action, swapTo }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        anchor = InkAnchor(
            section: try c.decode(Int.self, forKey: .sectionIndex), line: try c.decode(Int.self, forKey: .lineIndex),
            segment: try c.decode(Int.self, forKey: .segmentIndex))
        chord = try c.decode(String.self, forKey: .chord)
        word = try c.decodeIfPresent(String.self, forKey: .word) ?? ""
        switch try c.decode(String.self, forKey: .action) {
        case "hide": kind = .hide
        case "strike": kind = .strike
        case "swap": kind = .play(try c.decodeIfPresent(String.self, forKey: .swapTo) ?? "")
        case let other: throw DecodingError.dataCorruptedError(forKey: .action, in: c, debugDescription: "unknown chord mark \(other)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(anchor.section, forKey: .sectionIndex)
        try c.encode(anchor.line, forKey: .lineIndex)
        try c.encode(anchor.segment, forKey: .segmentIndex)
        try c.encode(chord, forKey: .chord)
        try c.encode(word, forKey: .word)
        switch kind {
        case .hide: try c.encode("hide", forKey: .action)
        case .strike: try c.encode("strike", forKey: .action)
        case .play(let to):
            try c.encode("swap", forKey: .action)
            try c.encode(to, forKey: .swapTo)
        case .added:
            throw EncodingError.invalidValue(kind, EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "an added chord is not a mark"))
        }
    }
}

public enum ChordMarks: Sendable {
    /// A mark the team's change took away: the mark, and the chord that stands where it was now, if one does.
    public struct Dropped: Equatable, Sendable {
        public var mark: ChordMark
        public var now: String?
    }

    /// The server keeps a word of 200 characters at most.
    public static let wordLimit = 200

    /// The words a mark remembers: the segment's text without the spaces around it.
    public static func word(of segment: ChartSegmentModel) -> String {
        String(segment.text.trimmingCharacters(in: .whitespaces).prefix(wordLimit))
    }

    /// "D/F#" and "D/F♯" are one chord; text that is not a chord has to match letter for letter.
    public static func sameChord(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard let x = Chord.parse(a), let y = Chord.parse(b) else { return false }
        return x == y
    }

    public static func segment(at anchor: InkAnchor, in sections: [ChartSectionModel]) -> ChartSegmentModel? {
        guard sections.indices.contains(anchor.section), sections[anchor.section].lines.indices.contains(anchor.line) else { return nil }
        let segments = sections[anchor.section].lines[anchor.line].segments
        return segments.indices.contains(anchor.segment) ? segments[anchor.segment] : nil
    }

    /// The chart as this person sees it. Reading, a hidden chord is gone (its words stay, so nothing else moves), a struck one is marked, and a
    /// swapped one shows the chord they play with the team's kept on the mark. Editing, a hidden chord stays in view as a ghost, to be brought back.
    /// A mark whose chord is not where it says any more is left out here; the song page drops it and tells the person.
    public static func apply(_ marks: [ChordMark], to sections: [ChartSectionModel], editing: Bool) -> [ChartSectionModel] {
        guard !marks.isEmpty else { return sections }
        var out = sections
        for mark in marks {
            let a = mark.anchor
            guard var seg = segment(at: a, in: out), let chord = seg.chord, sameChord(chord, mark.chord) else { continue }
            switch mark.kind {
            case .hide:
                seg.mark = .hide
                if !editing { seg.chord = nil }
            case .strike: seg.mark = .strike
            case .play(let to):
                seg.chord = to
                seg.mark = .play(chord)
            case .added: continue
            }
            out[a.section].lines[a.line].segments[a.segment] = seg
        }
        return out
    }

    /// The same marks for the chart written in another key (a Sunday's lineup key): their chords move as the chart's did.
    public static func transposed(_ marks: [ChordMark], from: String, to: String) -> [ChordMark] {
        guard KeyNames.normalized(from) != KeyNames.normalized(to) else { return marks }
        let t = Transposition(playing: from, in: to)
        return marks.map { mark in
            var m = mark
            m.chord = ChordPro.transposed(chord: mark.chord, by: t)
            if case .play(let chord) = mark.kind { m.kind = .play(ChordPro.transposed(chord: chord, by: t)) }
            return m
        }
    }

    /// Finds each mark's chord in the chart again after the chart changed. A mark stays where its chord still is, whatever happened to the words
    /// under it. A chord that moved along its line, or to another line of its section, with the same words under it, takes its mark along.
    /// Anything else drops the mark, and `dropped` says what stands in its place now. No two kept marks share a chord.
    public static func reconcile(_ marks: [ChordMark], with sections: [ChartSectionModel]) -> (kept: [ChordMark], dropped: [Dropped]) {
        var kept: [ChordMark?] = Array(repeating: nil, count: marks.count)
        var taken = Set<InkAnchor>()
        // Marks still at their place come first, so a mark looking for a new place never takes theirs.
        for (i, mark) in marks.enumerated() {
            guard let seg = segment(at: mark.anchor, in: sections), let chord = seg.chord, sameChord(chord, mark.chord), !taken.contains(mark.anchor) else {
                continue
            }
            var m = mark
            m.word = word(of: seg)
            kept[i] = m
            taken.insert(mark.anchor)
        }
        var dropped: [Dropped] = []
        for (i, mark) in marks.enumerated() where kept[i] == nil {
            if let anchor = place(for: mark, in: sections, avoiding: taken) {
                var m = mark
                m.anchor = anchor
                kept[i] = m
                taken.insert(anchor)
            } else {
                dropped.append(Dropped(mark: mark, now: chordNow(for: mark, in: sections)))
            }
        }
        return (kept.compactMap { $0 }, dropped)
    }

    /// Where a mark's chord went: the same chord over the same words, nearest on its own line, else the one place in its section.
    private static func place(for mark: ChordMark, in sections: [ChartSectionModel], avoiding taken: Set<InkAnchor>) -> InkAnchor? {
        let a = mark.anchor
        guard sections.indices.contains(a.section) else { return nil }
        let section = sections[a.section]
        func candidates(line: Int) -> [InkAnchor] {
            guard section.lines.indices.contains(line) else { return [] }
            return section.lines[line].segments.enumerated().compactMap { index, seg in
                guard let chord = seg.chord, sameChord(chord, mark.chord), word(of: seg) == GodRule.text(mark.word) else { return nil }
                let anchor = InkAnchor(section: a.section, line: line, segment: index)
                return taken.contains(anchor) ? nil : anchor
            }
        }
        if let near = candidates(line: a.line).min(by: { abs($0.segment - a.segment) < abs($1.segment - a.segment) }) { return near }
        let elsewhere = section.lines.indices.filter { $0 != a.line }.flatMap(candidates)
        return elsewhere.count == 1 ? elsewhere[0] : nil
    }

    /// The chord that stands over a dropped mark's words now, if they are still under one on their line: the chord the team changed it to.
    /// Words no chord starts with any more mean the chord was taken out.
    private static func chordNow(for mark: ChordMark, in sections: [ChartSectionModel]) -> String? {
        let a = mark.anchor
        guard sections.indices.contains(a.section), sections[a.section].lines.indices.contains(a.line) else { return nil }
        let segments = sections[a.section].lines[a.line].segments
        let same = segments.indices.filter { segments[$0].chord != nil && word(of: segments[$0]) == GodRule.text(mark.word) }
        return same.min(by: { abs($0 - a.segment) < abs($1 - a.segment) }).flatMap { segments[$0].chord }
    }

    /// The marks that still have their chord, one per chord: `reconcile` without the account of what was dropped.
    public static func settle(_ marks: [ChordMark], with sections: [ChartSectionModel]) -> [ChordMark] { reconcile(marks, with: sections).kept }

    /// Marks on one edited line follow their segments through `map` (ChartLineModel.segmentMap), as ink does.
    public static func remapped(_ marks: [ChordMark], section: Int, line: Int, by map: [Int: Int]) -> [ChordMark] {
        marks.map { mark in
            guard mark.anchor.section == section, mark.anchor.line == line, let to = map[mark.anchor.segment] else { return mark }
            var m = mark
            m.anchor.segment = to
            return m
        }
    }

    /// The one line the person reads once about marks the team's change took away. `name` spells a chord the way their chart does.
    public static func notice(for dropped: [Dropped], isBand: Bool = false, name: (String) -> String = { $0 }) -> String? {
        guard let first = dropped.first else { return nil }
        if dropped.count == 1 {
            let chord = name(first.mark.chord)
            if let now = first.now, !sameChord(now, first.mark.chord) {
                return isBand
                    ? String(localized: "Your mark on \(chord) was removed: the band changed it to \(name(now)).")
                    : String(localized: "Your mark on \(chord) was removed: the team changed it to \(name(now)).")
            }
            return isBand
                ? String(localized: "Your mark on \(chord) was removed: the band took that chord out.")
                : String(localized: "Your mark on \(chord) was removed: the team took that chord out.")
        }
        let names = dropped.map { name($0.mark.chord) }
        let list = names.dropLast().joined(separator: ", ")
        return isBand
            ? String(localized: "Your marks on \(list) and \(names.last!) were removed: the band changed those chords.")
            : String(localized: "Your marks on \(list) and \(names.last!) were removed: the team changed those chords.")
    }
}
