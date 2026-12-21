import ChordKit
import Foundation

/// One guitar or ukulele fingering from chords-db (MIT), low string to high: frets are relative to `baseFret` (1 is the base fret), 0 open, -1 muted.
public struct ChordShape: Hashable, Decodable, Sendable {
    public var frets: [Int]
    public var fingers: [Int]
    public var baseFret: Int
    var barres: [Int]

    public enum CodingKeys: String, CodingKey, Sendable {
        case frets = "f"
        case fingers = "g"
        case baseFret = "b"
        case barres = "r"
    }

    /// Absolute frets for the diagram: 0 open, -1 muted, otherwise baseFret + relative - 1.
    public var absoluteFrets: [Int] { frets.map { $0 > 0 ? $0 + baseFret - 1 : $0 } }

    /// The widest barre, as the diagram draws it, if any.
    var barre: (fret: Int, from: Int, to: Int)? {
        guard let rel = barres.first else { return nil }
        let strings = frets.indices.filter { frets[$0] == rel }
        guard let from = strings.first, let to = strings.last, from < to else { return nil }
        return (rel + baseFret - 1, from, to)
    }
}

/// What a chord shows: its fingerings, best first, and for each one a line to print with it when it is not exactly the chord asked for.
public struct ChordLookup: Equatable, Sendable {
    public var shapes: [ChordShape]
    /// One per shape.
    public var notes: [String?]

    public init(shapes: [ChordShape], note: String?) {
        self.shapes = shapes
        notes = Array(repeating: note, count: shapes.count)
    }
}

/// The bundled chord shapes, looked up by the chord a chart shows. Works with networking off (PRD 6.1 C).
///
/// A fingering is shown for a chord only when it sounds every note the chord must have and none outside it, so a diagram never shows another
/// chord. The kind's own fingerings come first; then any fingering of that root that fits; then, for a chord with no fingering at all, the
/// largest simpler chord that fits inside it, with a line saying so (Am13 shows Am11).
public final class ChordShapes: Sendable {
    /// Guitar, in standard tuning.
    public static let shared = ChordShapes()
    /// Ukulele, in standard G C E A tuning (PLS-332). It has no slash-chord shapes, so a slash chord shows its plain chord.
    public static let ukulele = ChordShapes(url: fileURL(ukulele: true), isUkulele: true)

    /// Where the package keeps a shapes file: the data is a package resource, so `Bundle.main` does not hold it.
    public static func fileURL(ukulele: Bool) -> URL? {
        Bundle.module.url(forResource: ukulele ? "UkuleleShapes" : "ChordShapes", withExtension: "json")
    }

    private struct File: Decodable { var keys: [String: [String: [ChordShape]]] }
    private let keys: [String: [String: [ChordShape]]]
    private let isUkulele: Bool
    /// Each open string's pitch class and absolute pitch, low string to high: guitar E A D G B E, ukulele G C E A.
    private let openPitch: [Int]

    /// Root pitch class to the key name the data uses.
    private static let keyNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    init(url: URL? = fileURL(ukulele: false), isUkulele: Bool = false) {
        self.isUkulele = isUkulele
        openPitch = isUkulele ? [67, 60, 64, 69] : [40, 45, 50, 55, 59, 64]
        if let url, let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data) {
            keys = file.keys
        } else {
            keys = [:]
        }
    }

    var isLoaded: Bool { !keys.isEmpty }

    /// The pitch classes a fingering sounds.
    private func sounds(_ shape: ChordShape) -> Set<Int> {
        Set(shape.absoluteFrets.enumerated().filter { $0.element >= 0 }.map { (openPitch[$0.offset] + $0.element) % 12 })
    }

    /// The pitch class of a fingering's lowest note.
    private func lowest(_ shape: ChordShape) -> Int? {
        shape.absoluteFrets.enumerated().filter { $0.element >= 0 }.map { openPitch[$0.offset] + $0.element }.min().map { $0 % 12 }
    }

    /// True when a fingering sounds every required note and none outside `all`. A ukulele has four strings, so a chord with five or more
    /// required notes takes four different chord notes, at least three of them required.
    private func fits(_ shape: ChordShape, all: Set<Int>, required: Set<Int>) -> Bool {
        let s = sounds(shape)
        guard s.isSubset(of: all) else { return false }
        if isUkulele && required.count > 4 { return s.count == 4 && s.intersection(required).count >= 3 }
        return required.isSubset(of: s)
    }

    /// Lowest position first, then the fewest muted strings.
    private static func position(_ shape: ChordShape) -> (Int, Int) { (shape.baseFret, shape.frets.filter { $0 < 0 }.count) }

    /// Every fingering for a chord, best first.
    public func shapes(for chord: Chord) -> [ChordShape] { lookup(for: chord).shapes }

    public func shapes(forName name: String) -> [ChordShape] { lookup(forName: name).shapes }

    public func lookup(forName name: String) -> ChordLookup {
        Chord.parse(name).map(lookup(for:)) ?? ChordLookup(shapes: [], note: nil)
    }

    public func lookup(for chord: Chord) -> ChordLookup {
        let none = ChordLookup(shapes: [], note: nil)
        guard let quality = ChordQuality.read(chord.quality), let bySuffix = keys[Self.keyNames[chord.root.pitchClass]] else { return none }
        let root = chord.root.pitchClass
        func shifted(_ set: Set<Int>) -> Set<Int> { Set(set.map { ($0 + root) % 12 }) }
        let all = shifted(quality.pitchClasses)
        let required = shifted(quality.required)
        let kind = ChordKinds.kind(of: quality)

        if let bass = chord.bass, !isUkulele {
            // A fingering whose lowest note is the bass, its own slash shapes first; else the chord's own shape and a line about the bass.
            let slash = (quality.isMinor ? "m" : "") + "/"
            let bassNames =
                [Self.keyNames[bass.pitchClass]]
                + (["C#": ["Db"], "Eb": ["D#"], "F#": ["Gb"], "Ab": ["G#"], "Bb": ["A#"]][Self.keyNames[bass.pitchClass]] ?? [])
            let withBass = all.union([bass.pitchClass])
            func hasBassLowest(_ shape: ChordShape) -> Bool {
                lowest(shape) == bass.pitchClass && sounds(shape).isSubset(of: withBass) && required.isSubset(of: sounds(shape))
            }
            let own = bassNames.flatMap { bySuffix[slash + $0] ?? [] }.filter(hasBassLowest)
            // Filtered before sorting: few of a root's fingerings pass, and sorting them all costs most of a lookup.
            let rest = bySuffix.keys.sorted().flatMap { bySuffix[$0] ?? [] }.filter(hasBassLowest).enumerated().sorted {
                let a = Self.position($0.element)
                let b = Self.position($1.element)
                return a == b ? $0.offset < $1.offset : a < b
            }.map(\.element)
            var seen = Set<ChordShape>()
            let shapes = (own + rest).filter { seen.insert($0).inserted }
            if !shapes.isEmpty { return ChordLookup(shapes: shapes, note: nil) }
        }

        var result = plainLookup(quality: quality, kind: kind, bySuffix: bySuffix, root: root, asked: chord)
        if let bass = chord.bass, !isUkulele, result.notes.allSatisfy({ $0 == nil }) {
            result.notes = result.shapes.map { shape in
                sounds(shape).contains(bass.pitchClass)
                    ? String(localized: "Bass note \(bass.name()) is not the lowest note in this shape.")
                    : String(localized: "Bass note \(bass.name()) is not in this shape.")
            }
        }
        return result
    }

    /// The chord with no bass note: its own fingerings, any that fit, then the largest simpler chord.
    private func plainLookup(quality: ChordQuality, kind: ChordKinds.Kind?, bySuffix: [String: [ChordShape]], root: Int, asked: Chord) -> ChordLookup {
        func shifted(_ set: Set<Int>) -> Set<Int> { Set(set.map { ($0 + root) % 12 }) }
        let all = shifted(quality.pitchClasses)
        let required = shifted(quality.required)
        if let suffix = kind?.suffix {
            let own = (bySuffix[suffix] ?? []).filter { fits($0, all: all, required: required) }
            if !own.isEmpty { return ChordLookup(shapes: own, note: nil) }
        }
        let found = bySuffix.keys.filter { !$0.contains("/") }.sorted().flatMap { bySuffix[$0] ?? [] }.enumerated().filter {
            fits($0.element, all: all, required: required)
        }
        .sorted {
            let a = Self.position($0.element)
            let b = Self.position($1.element)
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
        if !found.isEmpty { return ChordLookup(shapes: found, note: nil) }

        // The largest kind inside this chord that keeps its third (or its suspended note); the first in the table wins a tie.
        var best: (size: Int, kind: ChordKinds.Kind, shapes: [ChordShape])?
        for candidate in ChordKinds.kinds {
            guard let suffix = candidate.suffix, candidate.quality.pitchClasses.isSubset(of: quality.pitchClasses),
                candidate.quality.pitchClasses != quality.pitchClasses, candidate.quality.thirdSlot == quality.thirdSlot,
                best == nil || candidate.quality.tones.count > best!.size
            else { continue }
            let own = (bySuffix[suffix] ?? []).filter { fits($0, all: shifted(candidate.quality.pitchClasses), required: shifted(candidate.quality.required)) }
            if !own.isEmpty { best = (candidate.quality.tones.count, candidate, own) }
        }
        guard let best else { return ChordLookup(shapes: [], note: nil) }
        let shown = Chord(root: asked.root, quality: best.kind.symbol).name()
        let wanted = Chord(root: asked.root, quality: asked.quality).name()
        return ChordLookup(shapes: best.shapes, note: String(localized: "Showing \(shown): no shape for \(wanted) yet."))
    }
}
