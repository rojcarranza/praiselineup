import Foundation

/// One guitar or ukulele fingering from chords-db (MIT), low string to high: frets are relative to `baseFret` (1 is the base fret), 0 open, -1 muted.
struct ChordShape: Hashable, Decodable {
    var frets: [Int]
    var fingers: [Int]
    var baseFret: Int
    var barres: [Int]

    enum CodingKeys: String, CodingKey { case frets = "f", fingers = "g", baseFret = "b", barres = "r" }

    /// Absolute frets for the diagram: 0 open, -1 muted, otherwise baseFret + relative - 1.
    var absoluteFrets: [Int] { frets.map { $0 > 0 ? $0 + baseFret - 1 : $0 } }

    /// The widest barre, as the diagram draws it, if any.
    var barre: (fret: Int, from: Int, to: Int)? {
        guard let rel = barres.first else { return nil }
        let strings = frets.indices.filter { frets[$0] == rel }
        guard let from = strings.first, let to = strings.last, from < to else { return nil }
        return (rel + baseFret - 1, from, to)
    }
}

/// The bundled chord shapes, looked up by the chord a chart shows. Works with networking off (PRD 6.1 C).
final class ChordShapes: Sendable {
    /// Guitar, in standard tuning.
    static let shared = ChordShapes()
    /// Ukulele, in standard G C E A tuning (PLS-332). It has no slash-chord shapes, so a slash chord shows its plain chord.
    static let ukulele = ChordShapes(url: Bundle.main.url(forResource: "UkuleleShapes", withExtension: "json"))

    private struct File: Decodable { var keys: [String: [String: [ChordShape]]] }
    private let keys: [String: [String: [ChordShape]]]

    /// Root pitch class to the key name the data uses.
    private static let keyNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    init(url: URL? = Bundle.main.url(forResource: "ChordShapes", withExtension: "json")) {
        if let url, let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(File.self, from: data) {
            keys = file.keys
        } else {
            keys = [:]
        }
    }

    var isLoaded: Bool { !keys.isEmpty }

    /// Chart quality text to chords-db suffixes, first match wins.
    static func suffixes(for quality: String) -> [String] {
        switch quality {
        case "": ["major"]
        case "m", "min", "-": ["minor"]
        case "7": ["7"]
        case "m7", "min7", "-7": ["m7"]
        case "maj7", "M7", "Δ7", "Δ": ["maj7"]
        case "sus", "sus4": ["sus4"]
        case "sus2": ["sus2"]
        case "7sus4", "7sus": ["7sus4"]
        case "dim", "°": ["dim"]
        case "dim7", "°7": ["dim7"]
        case "aug", "+": ["aug"]
        case "6": ["6"]
        case "m6": ["m6"]
        case "9": ["9"]
        case "add9", "2", "add2": ["add9"]
        case "madd9", "m(add9)": ["madd9"]
        case "m7b5", "ø", "ø7": ["m7b5"]
        case "69", "6/9": ["69"]
        case "11": ["11"]
        case "13": ["13"]
        case "maj9": ["maj9"]
        case "m9": ["m9"]
        case "mmaj7", "mM7", "m(maj7)": ["mmaj7"]
        case "5": ["5"]
        default: []
        }
    }

    /// Every fingering for a chord, best first. A slash chord uses chords-db's own slash shapes when it has them
    /// ("C/E"); otherwise the plain chord's shapes, so a chart never shows "No diagram" for a bass note alone.
    func shapes(for chord: Chord) -> [ChordShape] {
        guard let bySuffix = keys[Self.keyNames[chord.root.pitchClass]] else { return [] }
        if let bass = chord.bass {
            let bassName = Self.keyNames[bass.pitchClass]
            let alt = ["C#": "Db", "Eb": "D#", "F#": "Gb", "Ab": "G#", "Bb": "A#"][bassName]
            for name in [bassName, alt].compactMap({ $0 }) {
                let suffix = (chord.isMinor ? "m" : "") + "/" + name
                if let s = bySuffix[suffix], !s.isEmpty { return s }
            }
        }
        for suffix in Self.suffixes(for: chord.quality) {
            if let s = bySuffix[suffix], !s.isEmpty { return s }
        }
        return []
    }

    func shapes(forName name: String) -> [ChordShape] {
        Chord.parse(name).map(shapes(for:)) ?? []
    }
}
