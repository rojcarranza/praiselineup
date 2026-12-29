// what a key saved on a song is called after the name of the song's key was corrected, checked on Songbook hymns in every key: the same
// chords where only the name changed, the same name where the chords moved with it; a chart with a few chords changed in the same save; and
// the chart a drawing's note carries, read back and left out when it cannot be read

import Foundation
import StarterSongs
import Testing

@testable import ChordKit
@testable import Domain

/// Intent (a drawing hid from everyone when a leader corrected the name of a song's key): "When a leader corrects only the name of a song's
/// key and no chord moves, every drawing on that chart still shows on it." A drawing belongs to the chords it was drawn on (PRD 6.6), so a
/// chart whose chords did move with the key hides it, as before.
struct KeyedChartTests {
    /// Songs a group could have typed under a wrong key name: one in twenty of the Songbook, since all of them take minutes.
    static let hymns = stride(from: 0, to: SampleGroup.allStarters.count, by: 20).map { SampleGroup.allStarters[$0] }

    /// The notes a chart plays in a view, counted from C: what a reader sees over the words, with no key's name in it.
    private func plays(_ song: Song, in view: String) -> [Int] {
        let steps = KeyNames.index(of: view) - KeyNames.index(of: song.key)
        return song.chart.sections.flatMap(\.lines).flatMap(\.segments).compactMap(\.chord).compactMap { Note.parse($0)?.note.pitchClass }
            .map { ($0 + steps + 12) % 12 }
    }

    /// The song editor's Key menu, which changes the name alone.
    private func renamed(_ song: Song, _ key: String) -> Song {
        var draft = SongEditorDraft(song: song)
        draft.key = key
        return draft.song(existing: song, id: song.id)
    }

    private func holy(_ chart: String, key: String) -> Song {
        Song(id: "holy", title: "Holy", artist: "", key: key, time: "4/4", bpm: 80, chordPro: "{title: Holy}\n{key: \(key)}\n\(chart)")
    }

    /// The keys a drawing could have been made in, another one for each hymn, so every name meets every saved key on many charts.
    private func savedKey(_ hymn: Int, _ name: String) -> String { KeyNames.all[(hymn + KeyNames.index(of: name)) % 12] }

    @Test(arguments: KeyNames.all + KeyNames.minor) func aCorrectedNameKeepsTheChordsASavedKeyPlayed(_ name: String) {
        for (i, hymn) in Self.hymns.enumerated() {
            let saved = savedKey(i, name)
            let corrected = renamed(hymn, name)
            let now = KeyedChart(hymn).key(saved, on: KeyedChart(corrected))
            #expect(plays(corrected, in: now) == plays(hymn, in: saved), "\(hymn.id) in \(hymn.key) corrected to \(name), saved in \(saved)")
        }
    }

    @Test(arguments: 0..<12) func chordsMovedWithTheKeyLeaveASavedKeyItsName(_ steps: Int) {
        for (i, hymn) in Self.hymns.enumerated() {
            let name = KeyNames.shifted(hymn.key, by: steps)
            let saved = savedKey(i, name)
            var moved = renamed(hymn, name)
            moved.chordPro = ChordPro.write(ChordPro.transposed(moved.chart, by: Transposition(from: KeyNames.note(hymn.key), to: KeyNames.note(name))))
            #expect(KeyedChart(hymn).key(saved, on: KeyedChart(moved)) == saved, "\(hymn.id) moved from \(hymn.key) to \(name), saved in \(saved)")
        }
    }

    /// D, G and A under the name G: the song is in D. A leader who corrects that also mends a chord or adds a line while the editor is open.
    @Test(arguments: [
        ("[D]Holy [G]holy [A]holy [D]Lord", "D"),
        ("[D]Holy [G]holy [Em]holy [D]Lord", "D"),
        ("[D]Holy [G]holy [A]holy [D]Lord\n[Bm]Early [F#m]in the [G]morning", "D"),
        ("[A]Holy [D]holy [E]holy [A]Lord", "G"),
        ("[A]Holy [D]holy [E7]holy [F#m]Lord", "G"),
    ])
    func aFewChordsChangedInTheSameSaveDoNotHideTheMove(_ chart: String, _ name: String) {
        let song = holy("[D]Holy [G]holy [A]holy [D]Lord", key: "G")
        #expect(KeyedChart(song).key("G", on: KeyedChart(holy(chart, key: "D"))) == name)
    }

    @Test func aSongWithNoChordsKeepsItsDrawingsUnderTheNewName() {
        #expect(KeyedChart(holy("Holy holy holy", key: "G")).key("G", on: KeyedChart(holy("Holy holy holy", key: "Em"))) == "E")
    }

    @Test func aDrawingsNoteCarriesTheChartItWasDrawnOn() throws {
        let hymn = try #require(Self.hymns.first)
        let drawn = InkLayer(
            key: hymn.key, capo: 0, lyricsOnly: false, groups: [InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 0), drawing: Data([1]))])
        let sent = try #require(drawn.kept(on: hymn).noteBody)
        let note = try #require(InkLayer.note(in: sent))
        #expect(note.chart == KeyedChart(hymn))
        #expect(note.groups == drawn.groups)
    }

    /// A note comes from any phone and any version of the app. One without a chart, or with one this app cannot read, is still a drawing.
    @Test(arguments: [
        #""ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[]}"#,
        #""ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":null}"#,
        #""ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":"G"}"#,
        #""ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":{"roots":[1]}}"#,
    ])
    func aNoteWithNoReadableChartIsStillADrawing(_ body: String) throws {
        let note = try #require(InkLayer.note(in: "{\(body)}"))
        #expect(note.key == "G")
        #expect(note.chart == nil)
    }

    @Test(arguments: ["[]", "[1,2]", "[0,0,-1,0,0,0,0,0,0,0,0,0]", "[9223372036854775807,9223372036854775807,0,0,0,0,0,0,0,0,0,0]", #""many""#])
    func countsThatAreNotTwelveNumbersOfChordsAreReadAsNone(_ roots: String) throws {
        let body = #"{"ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":{"key":"G","roots":\#(roots)}}}"#
        let note = try #require(InkLayer.note(in: body))
        #expect(note.chart?.roots == Array(repeating: 0, count: 12))
    }
}
