import ChordKit
import Domain
import Foundation

@testable import PraiseLineup

// Reads R31's cases, one a line, and prints the song at the end of each: its title, its short artist name, the lines under its chart and the
// chart's own credit lines. `R31_cases.py` says how a case is written.

let body = ["{key: G}", "", "{start_of_verse: Verse 1}", "[G]Holy [C]holy", "{end_of_verse}", ""]
func chart(_ name: String, _ directives: [String]) -> String { (["{title: \(name)}"] + directives + body).joined(separator: "\n") }
func isDirective(_ item: String) -> Bool { item.trimmingCharacters(in: .whitespaces).hasPrefix("{") }
func values(_ name: String, _ items: [String]) -> [String] { items.filter { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) } }

func made(_ words: [String]) -> Song {
    let items = Array(words.dropFirst(2))
    switch words[0] {
    case "new", "songbook":
        return Song(
            id: UUID().uuidString, title: words[1], artist: words[2], key: "G", time: "4/4", bpm: 80, starter: words[0] == "songbook",
            credits: words.dropFirst(3).filter { !isDirective($0) }, chordPro: chart(words[1], words.dropFirst(3).filter(isDirective)))
    case "file":
        let file = URL(fileURLWithPath: "/sheet.cho")
        let read = SongImport.textCandidate(url: file, kind: .chordPro, text: chart(words[1], items), emptyProblem: "empty")
        guard let song = read.song else { fatalError("the import read no song in \(words): \(read.problems)") }
        return song
    case "sheet":
        var reading = SongSelectReading(fileName: "sheet.pdf", title: words[1], writtenKey: "G")
        reading.writers = values("writer", items)
        reading.copyright = values("copyright", items)
        reading.ccliNumber = values("number", items).first
        reading.licence = values("licence", items).first
        reading.sections = ChordPro.parse(chart(words[1], [])).sections
        guard let song = SongImport.song(from: reading) else { fatalError("the sheet gave no song in \(words)") }
        return song
    default: fatalError("no song reads \(words)")
    }
}

/// A save and the read of the server's answer, by the app's own two functions. The server keeps each field with the spaces around it taken off.
func saved(_ song: Song) -> Song {
    let state = SavedState()
    let sent = state.songBody(song, baseVersion: nil)
    func kept(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    return state.song(
        from: SongDTO(
            id: UUID(), starter: false, title: kept(sent.title), artist: kept(sent.artist), writers: kept(sent.writers), copyright: kept(sent.copyright),
            publisher: kept(sent.publisher), ccliSongNumber: sent.ccliSongNumber, chordpro: sent.chordpro, key: sent.key, tempo: sent.tempo,
            timeSignature: sent.timeSignature ?? "4/4", stageNote: "", feel: "", countIn: true, archived: false, version: 1))
}

@MainActor func after(_ song: Song, _ words: [String]) -> Song {
    let items = Array(words.dropFirst())
    var next = song
    switch words[0] {
    case "save": return saved(song)
    case "reopen":
        guard let file = try? JSONEncoder().encode(song), let read = try? JSONDecoder().decode(Song.self, from: file) else {
            fatalError("the phone's file is lost")
        }
        return read
    case "edit":
        var draft = SongEditorDraft(song: song)
        values("title", items).first.map { draft.title = $0 }
        values("writers", items).first.map { draft.writers = $0 }
        values("copyright", items).first.map { draft.copyright = $0 }
        values("number", items).first.map { draft.ccli = $0 }
        return draft.song(existing: song, id: song.id)
    case "again": return SongEditorDraft(song: song).songAgain(of: song, id: UUID().uuidString)
    case "chart": next.chordPro = chart(song.title, items)
    case "mix":
        var other = made(Array(words.dropFirst(2)))
        // An import's id comes from its title or number, and a person combines two songs, never one with itself.
        other.id = UUID().uuidString
        next = Store.combined(
            name: words[1], first: song, second: other,
            picks: [.init(songID: song.id, sectionIndex: 0), .init(songID: other.id, sectionIndex: 0)], key: "G")
    default: fatalError("no step reads \(words)")
    }
    return next
}

setvbuf(stdout, nil, _IOLBF, 0)
while let line = readLine() {
    let parts = line.components(separatedBy: " -> ").map { $0.components(separatedBy: ";") }
    var end = made(parts[0])
    for step in parts.dropFirst() { end = after(end, step) }
    let chart = ChordPro.credits(in: end.chordPro).directives
    print([end.title, end.artist, end.credits.joined(separator: ";"), chart.joined(separator: ";")].joined(separator: " ;; "))
}
