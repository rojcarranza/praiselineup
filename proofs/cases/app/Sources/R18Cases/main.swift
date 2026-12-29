import ChordKit
import Domain
import Foundation

// Runs R18's cases through the app's own code: `LineNotes` for notes, `InkView` for drawings, and `onNewSong` of both for a removed song saved
// again as new, which the store calls. One case a line in, what others are shown one line out. A case is moves with a semicolon between them, as proofs/cases/R18.lean reads them.
//
// Place 0 is where a chart edit moves items to: a note's section heading, or the chart's own name for a drawing's key. A place above it is a
// line of the section, or another key. A moved note stays stored on its line, and the section is cut to fewer lines, as the app has it.

/// Moves take the higher lines first, since cutting a line cuts those below it too.
let lines = 9
let keys = ["Gm", "A", "B", "C"]

func pieces(_ text: Substring) -> [Int] { text == "-" ? [] : text.split(separator: ",").compactMap { Int($0) } }
func words(_ pieces: [Int]) -> String { pieces.map(String.init).joined(separator: " ") }
func groups(_ pieces: [Int]) -> [InkGroup] { pieces.map { InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: $0), drawing: Data()) } }

func answer(_ line: String) -> String {
    var notes: [LineNote] = []
    var layers: [InkLayer] = []
    var count = lines
    for move in line.split(separator: ";") {
        if move == "again" {
            (notes, layers) = (notes.compactMap(\.onNewSong), layers.compactMap(\.onNewSong))
            continue
        }
        let word = move.split(separator: " ")
        guard word.count == 4, let place = Int(word[2]) else { return "unreadable case" }
        let at = place == 0 ? LineNote.heading : place - 1
        switch (word[0], word[1]) {
        case ("write", "note"):
            notes = LineNotes.saved(words(pieces(word[3])), in: notes, section: 0, line: at, lineCounts: [count], sent: true)
        case ("share", "note"):
            notes = LineNotes.sharing(word[3] == "on", in: notes, section: 0, line: at, lineCounts: [count], lineupSongID: "lineup")
        case ("moved", "note"):
            count = min(count, at)
        case ("write", "drawing"):
            layers = InkView(key: keys[place], capo: 0, lyricsOnly: false).drawn(groups(pieces(word[3])), in: layers)
        case ("share", "drawing"):
            layers = InkView(key: keys[place], capo: 0, lyricsOnly: false).sharing(word[3] == "on", in: layers, lineupSongID: "lineup")
        case ("moved", "drawing"):
            // An earlier version kept a drawing under "G" on a chart in Gm; both names are one view.
            for i in layers.indices where layers[i].key == keys[place] { layers[i].key = "G" }
        default: return "unreadable case"
        }
    }
    let seen =
        notes.filter { $0.shared == true && $0.deleted != true }.flatMap { $0.text.split(separator: " ").compactMap { Int($0) } }
        + layers.filter { $0.shared == true }.flatMap { $0.groups.map(\.anchor.segment) }
    return seen.isEmpty ? "nothing" : Set(seen).sorted().map(String.init).joined(separator: ",")
}

while let line = readLine() { print(answer(line)) }
