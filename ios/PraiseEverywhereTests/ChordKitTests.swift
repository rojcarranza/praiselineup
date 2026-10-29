import XCTest
@testable import PraiseEverywhere

/// Intent (PRE-9 piece 2, done when): "every chord in the five hymns spells correctly in all 12 keys" and
/// "Capo 2 on a song in A shows G shapes". The expected spellings are written by hand from music theory, not derived from the code.
final class ChordKitTests: XCTestCase {
    /// The diatonic chords of each key, in the design's 12 key names: I ii iii IV V vi, then V7 and I7 as the hymns use them.
    /// Spelled the way a chart in that key is written (A♭ major has D♭, not C♯; F♯ major has A♯m).
    static let keyTable: [String: (I: String, ii: String, iii: String, IV: String, V: String, vi: String)] = [
        "C": ("C", "Dm", "Em", "F", "G", "Am"),
        "D♭": ("D♭", "E♭m", "Fm", "G♭", "A♭", "B♭m"),
        "D": ("D", "Em", "F♯m", "G", "A", "Bm"),
        "E♭": ("E♭", "Fm", "Gm", "A♭", "B♭", "Cm"),
        "E": ("E", "F♯m", "G♯m", "A", "B", "C♯m"),
        "F": ("F", "Gm", "Am", "B♭", "C", "Dm"),
        "F♯": ("F♯", "G♯m", "A♯m", "B", "C♯", "D♯m"),
        "G": ("G", "Am", "Bm", "C", "D", "Em"),
        "A♭": ("A♭", "B♭m", "Cm", "D♭", "E♭", "Fm"),
        "A": ("A", "Bm", "C♯m", "D", "E", "F♯m"),
        "B♭": ("B♭", "Cm", "Dm", "E♭", "F", "Gm"),
        "B": ("B", "C♯m", "D♯m", "E", "F♯", "G♯m"),
    ]

    /// Each hymn's chords named by their function in its written key.
    static let hymns: [(id: String, key: String, chords: [String: String])] = [
        ("holy", "D", ["D": "I", "Bm": "vi", "G": "IV", "A": "V"]),
        ("fount", "D", ["D": "I", "G": "IV", "A": "V"]),
        ("vision", "D", ["D": "I", "G": "IV", "A": "V", "Bm": "vi"]),
        ("well", "C", ["C": "I", "F": "IV", "Am": "vi", "D7": "II7", "G": "V", "G7": "V7"]),
        ("grace", "G", ["G": "I", "G7": "I7", "C": "IV", "Em": "vi", "D": "V"]),
    ]

    private func expected(_ function: String, in key: String) -> String {
        let t = Self.keyTable[key]!
        switch function {
        case "I": return t.I
        case "ii": return t.ii
        case "iii": return t.iii
        case "IV": return t.IV
        case "V": return t.V
        case "vi": return t.vi
        case "V7": return t.V + "7"
        case "I7": return t.I + "7"
        case "II7": return String(t.ii.dropLast()) + "7" // the secondary dominant D7 in C is the major chord on ii
        default: XCTFail("unknown function \(function)"); return ""
        }
    }

    func testEveryHymnChordSpellsCorrectlyInAllTwelveKeys() {
        for hymn in Self.hymns {
            let song = SampleChurch.songs.first { $0.id == hymn.id }!
            let written = Set(song.chart.chords)
            XCTAssertEqual(written, Set(hymn.chords.keys), "\(hymn.id): the chart's chords are not the ones the table expects")
            for key in KeyNames.all {
                let display = ChordDisplay(writtenKey: song.key, key: key)
                for (chord, function) in hymn.chords {
                    XCTAssertEqual(display.name(for: chord), expected(function, in: key), "\(hymn.id): \(chord) in \(key)")
                }
            }
        }
    }

    func testCapoShowsShapesForTheLowerKey() {
        // Capo 2 on a song in A: the chart shows G shapes (A → G, D → C, E → D, F♯m → Em).
        let capo2 = ChordDisplay(writtenKey: "A", key: "A", capo: 2)
        XCTAssertEqual(["A", "D", "E", "F♯m", "Bm"].map(capo2.name(for:)), ["G", "C", "D", "Em", "Am"])
        XCTAssertEqual(capoDescription(key: "A", capo: 2), "Capo 2: play G shapes, sounds in A")
        XCTAssertEqual(capoDescription(key: "A", capo: 0), "No capo. Chords show as they sound.")
        // Amazing Grace moved to A and played with capo 2 keeps its G shapes.
        let grace = ChordDisplay(writtenKey: "G", key: "A", capo: 2)
        XCTAssertEqual(["G", "G7", "C", "Em", "D"].map(grace.name(for:)), ["G", "G7", "C", "Em", "D"])
        // Capo 3 in E♭ gives C shapes; capo 1 in F gives E shapes.
        XCTAssertEqual(ChordDisplay(writtenKey: "E♭", key: "E♭", capo: 3).name(for: "Bb"), "G")
        XCTAssertEqual(ChordDisplay(writtenKey: "F", key: "F", capo: 1).name(for: "F"), "E")
    }

    func testSlashChordsAndSpellingEdges() {
        XCTAssertEqual(ChordDisplay(writtenKey: "C", key: "D♭").name(for: "C/E"), "D♭/F")
        XCTAssertEqual(ChordDisplay(writtenKey: "G", key: "A").name(for: "D/F#"), "E/G♯")
        XCTAssertEqual(ChordDisplay(writtenKey: "C", key: "B").name(for: "Fmaj7"), "Emaj7")
        XCTAssertEqual(ChordDisplay(writtenKey: "C", key: "F♯").name(for: "Bdim"), "E♯dim".replacingOccurrences(of: "E♯", with: "F"), "E♯ simplifies to F")
        XCTAssertEqual(ChordDisplay(writtenKey: "E", key: "F").name(for: "B"), "C")
        XCTAssertEqual(ChordDisplay(writtenKey: "C", key: "C").name(for: "N.C."), "N.C.", "non-chords pass through")
        XCTAssertEqual(KeyNames.normalized("Gb"), "F♯")
        XCTAssertEqual(KeyNames.normalized("A#m"), "B♭m")
        XCTAssertEqual(KeyNames.shifted("A", by: -2), "G")
        XCTAssertEqual(KeyNames.shifted("C", by: -1), "B")
    }

    func testChordProRoundTripsSectionsNotesAndRepeats() {
        let song = SampleChurch.songs.first { $0.id == "grace" }!
        let chart = song.chart
        XCTAssertEqual(chart.sections.map(\.label), ["Verse 1", "Verse 2", "Verse 3", nil])
        XCTAssertEqual(chart.sections[3].repeatOf, "Verse 1")
        XCTAssertEqual(chart.sections[0].lines[1].note, "softly here")
        XCTAssertEqual(chart.sections[2].note, "drums out")
        XCTAssertEqual(chart.sections[0].lines[0].segments.map(\.chord), [nil, "G", "G7", "C", "G"])
        XCTAssertEqual(chart.sections[0].lines[0].segments.map(\.text), ["A", "mazing ", "grace, how ", "sweet the ", "sound"])
        XCTAssertEqual(ChordPro.parse(ChordPro.write(chart)), chart, "writing and re-reading keeps the chart")
        let moved = ChordPro.transposed(chart, by: Transposition(from: KeyNames.note("G"), to: KeyNames.note("A")))
        XCTAssertEqual(moved.sections[0].lines[1].chordPro, "That [A]saved a [F#m]wretch like [E]me!")
    }
}
