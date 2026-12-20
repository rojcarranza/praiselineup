import Foundation

/// Every spelling a chart can print for each chord kind and the notes it must read as: the oracle for the chord reader (PLS-463). The kinds and
/// formulas are written from music theory (the notes in semitones above the root, and the ones a player may leave out), never from the reader.
/// The spellings are the app's own table, the ones in the captain's charts, the Wikibooks list of chord patterns, and the same symbols with
/// brackets or the long word. `chordsDbSuffix` is the key the bundled fingerings use, nil where the file has none.
enum ChordSpellingTable {
    struct Kind {
        var name: String
        var notes: [Int]
        var mayLeaveOut: [Int]
        var chordsDbSuffix: String?
        var spellings: [String]
    }

    static let kinds: [Kind] = [
        Kind(
            name: "major", notes: [0, 4, 7], mayLeaveOut: [], chordsDbSuffix: "major",
            spellings: ["", "M", "maj"]),
        Kind(
            name: "minor", notes: [0, 3, 7], mayLeaveOut: [], chordsDbSuffix: "minor",
            spellings: ["m", "min", "-", "mi"]),
        Kind(
            name: "5", notes: [0, 7], mayLeaveOut: [], chordsDbSuffix: "5",
            spellings: ["5", "(no3)", "no3"]),
        Kind(
            name: "sus4", notes: [0, 5, 7], mayLeaveOut: [], chordsDbSuffix: "sus4",
            spellings: ["sus4", "sus", "4", "(sus4)", "(sus)"]),
        Kind(
            name: "sus2", notes: [0, 2, 7], mayLeaveOut: [], chordsDbSuffix: "sus2",
            spellings: ["sus2", "(sus2)"]),
        Kind(
            name: "two", notes: [0, 2, 7], mayLeaveOut: [], chordsDbSuffix: "sus2",
            spellings: ["2"]),
        Kind(
            name: "sus2sus4", notes: [0, 2, 5, 7], mayLeaveOut: [], chordsDbSuffix: "sus2sus4",
            spellings: ["sus2sus4"]),
        Kind(
            name: "add9", notes: [0, 4, 7, 2], mayLeaveOut: [7], chordsDbSuffix: "add9",
            spellings: ["add9", "add2", "(add9)", "(add2)"]),
        Kind(
            name: "madd9", notes: [0, 3, 7, 2], mayLeaveOut: [7], chordsDbSuffix: "madd9",
            spellings: ["madd9", "m(add9)", "madd2", "m(add2)"]),
        Kind(
            name: "add11", notes: [0, 4, 7, 5], mayLeaveOut: [7], chordsDbSuffix: "add11",
            spellings: ["add4", "add11", "(add4)"]),
        Kind(
            name: "madd11", notes: [0, 3, 7, 5], mayLeaveOut: [7], chordsDbSuffix: nil,
            spellings: ["m(add4)", "madd4", "madd11"]),
        Kind(
            name: "6", notes: [0, 4, 7, 9], mayLeaveOut: [7], chordsDbSuffix: "6",
            spellings: ["6", "add6", "M6"]),
        Kind(
            name: "m6", notes: [0, 3, 7, 9], mayLeaveOut: [7], chordsDbSuffix: "m6",
            spellings: ["m6", "min6", "mi6", "-6"]),
        Kind(
            name: "69", notes: [0, 4, 7, 9, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "69",
            spellings: ["69", "6/9", "6(9)", "6add9"]),
        Kind(
            name: "m69", notes: [0, 3, 7, 9, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "m69",
            spellings: ["m69", "m6/9"]),
        Kind(
            name: "7", notes: [0, 4, 7, 10], mayLeaveOut: [7], chordsDbSuffix: "7",
            spellings: ["7", "dom7"]),
        Kind(
            name: "maj7", notes: [0, 4, 7, 11], mayLeaveOut: [7], chordsDbSuffix: "maj7",
            spellings: ["maj7", "M7", "Δ7", "Δ", "ma7", "Maj7", "△7"]),
        Kind(
            name: "m7", notes: [0, 3, 7, 10], mayLeaveOut: [7], chordsDbSuffix: "m7",
            spellings: ["m7", "min7", "-7", "mi7"]),
        Kind(
            name: "mmaj7", notes: [0, 3, 7, 11], mayLeaveOut: [7], chordsDbSuffix: "mmaj7",
            spellings: ["mmaj7", "mM7", "m(maj7)", "m/maj7", "m/ma7", "m/M7", "-Δ7", "mΔ", "mMaj7", "min(maj7)"]),
        Kind(
            name: "dim", notes: [0, 3, 6], mayLeaveOut: [], chordsDbSuffix: "dim",
            spellings: ["dim", "°"]),
        Kind(
            name: "dim7", notes: [0, 3, 6, 9], mayLeaveOut: [], chordsDbSuffix: "dim7",
            spellings: ["dim7", "°7"]),
        Kind(
            name: "m7b5", notes: [0, 3, 6, 10], mayLeaveOut: [], chordsDbSuffix: "m7b5",
            spellings: ["m7b5", "ø", "ø7", "m7♭5", "m7(b5)", "min7b5", "mi7b5", "-7b5"]),
        Kind(
            name: "aug", notes: [0, 4, 8], mayLeaveOut: [], chordsDbSuffix: "aug",
            spellings: ["aug", "+", "(#5)", "+5"]),
        Kind(
            name: "b5", notes: [0, 4, 6], mayLeaveOut: [], chordsDbSuffix: "alt",
            spellings: ["(b5)"]),
        Kind(
            name: "7sus4", notes: [0, 5, 7, 10], mayLeaveOut: [7], chordsDbSuffix: "7sus4",
            spellings: ["7sus4", "7sus", "7(sus4)", "7(sus)"]),
        Kind(
            name: "7sus2", notes: [0, 2, 7, 10], mayLeaveOut: [7], chordsDbSuffix: nil,
            spellings: ["7sus2"]),
        Kind(
            name: "aug7", notes: [0, 4, 8, 10], mayLeaveOut: [], chordsDbSuffix: "aug7",
            spellings: ["aug7", "+7", "7#5", "7(#5)", "7+"]),
        Kind(
            name: "7b5", notes: [0, 4, 6, 10], mayLeaveOut: [], chordsDbSuffix: "7b5",
            spellings: ["7b5", "7(b5)"]),
        Kind(
            name: "7b9", notes: [0, 4, 7, 10, 1], mayLeaveOut: [7, 0], chordsDbSuffix: "7b9",
            spellings: ["7b9", "7(b9)"]),
        Kind(
            name: "7#9", notes: [0, 4, 7, 10, 3], mayLeaveOut: [7, 0], chordsDbSuffix: "7#9",
            spellings: ["7#9", "7(#9)"]),
        Kind(
            name: "7#11", notes: [0, 4, 7, 10, 6], mayLeaveOut: [7, 0], chordsDbSuffix: nil,
            spellings: ["7#11", "7(#11)"]),
        Kind(
            name: "9", notes: [0, 4, 7, 10, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "9",
            spellings: ["9"]),
        Kind(
            name: "maj9", notes: [0, 4, 7, 11, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "maj9",
            spellings: ["maj9", "M9", "ma9", "Δ9", "Maj9"]),
        Kind(
            name: "m9", notes: [0, 3, 7, 10, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "m9",
            spellings: ["m9", "min9", "mi9", "-9"]),
        Kind(
            name: "9sus4", notes: [0, 5, 7, 10, 2], mayLeaveOut: [7, 0], chordsDbSuffix: nil,
            spellings: ["9sus4", "9sus"]),
        Kind(
            name: "11", notes: [0, 4, 7, 10, 2, 5], mayLeaveOut: [4, 7, 2, 0], chordsDbSuffix: "11",
            spellings: ["11"]),
        Kind(
            name: "m11", notes: [0, 3, 7, 10, 2, 5], mayLeaveOut: [7, 2, 0], chordsDbSuffix: "m11",
            spellings: ["m11", "min11", "mi11", "-11", "m7(add11)", "m7(add4)", "m7add11", "m7add4"]),
        Kind(
            name: "13", notes: [0, 4, 7, 10, 2, 5, 9], mayLeaveOut: [7, 2, 5, 0], chordsDbSuffix: "13",
            spellings: ["13"]),
        Kind(
            name: "maj13", notes: [0, 4, 7, 11, 2, 5, 9], mayLeaveOut: [7, 2, 5, 0], chordsDbSuffix: "maj13",
            spellings: ["maj13", "M13"]),
        Kind(
            name: "m13", notes: [0, 3, 7, 10, 2, 5, 9], mayLeaveOut: [7, 2, 5, 0], chordsDbSuffix: nil,
            spellings: ["m13", "min13", "-13"]),
        Kind(
            name: "maj7#11", notes: [0, 4, 7, 11, 6], mayLeaveOut: [7, 0], chordsDbSuffix: nil,
            spellings: ["maj7#11", "maj7(#11)", "M7#11"]),
        Kind(
            name: "maj7#5", notes: [0, 4, 8, 11], mayLeaveOut: [], chordsDbSuffix: "maj7#5",
            spellings: ["maj7#5", "maj7(#5)", "M7#5", "+M7"]),
        Kind(
            name: "maj7b5", notes: [0, 4, 6, 11], mayLeaveOut: [], chordsDbSuffix: "maj7b5",
            spellings: ["maj7b5", "maj7(b5)"]),
        Kind(
            name: "maj11", notes: [0, 4, 7, 11, 2, 5], mayLeaveOut: [7, 2, 0, 4], chordsDbSuffix: "maj11",
            spellings: ["maj11"]),
        Kind(
            name: "mmaj9", notes: [0, 3, 7, 11, 2], mayLeaveOut: [7, 0], chordsDbSuffix: "mmaj9",
            spellings: ["mmaj9", "mM9"]),
        Kind(
            name: "mmaj11", notes: [0, 3, 7, 11, 2, 5], mayLeaveOut: [7, 2, 0], chordsDbSuffix: "mmaj11",
            spellings: ["mmaj11"]),
        Kind(
            name: "mmaj7b5", notes: [0, 3, 6, 11], mayLeaveOut: [], chordsDbSuffix: "mmaj7b5",
            spellings: ["mmaj7b5"]),
        Kind(
            name: "aug9", notes: [0, 4, 8, 10, 2], mayLeaveOut: [0], chordsDbSuffix: "aug9",
            spellings: ["aug9", "9#5", "+9"]),
        Kind(
            name: "9b5", notes: [0, 4, 6, 10, 2], mayLeaveOut: [0], chordsDbSuffix: "9b5",
            spellings: ["9b5"]),
        Kind(
            name: "9#11", notes: [0, 4, 7, 10, 2, 6], mayLeaveOut: [7, 0, 2], chordsDbSuffix: "9#11",
            spellings: ["9#11", "9(#11)"]),
        Kind(
            name: "maj7sus2", notes: [0, 2, 7, 11], mayLeaveOut: [7], chordsDbSuffix: "maj7sus2",
            spellings: ["maj7sus2"]),
    ]
}
