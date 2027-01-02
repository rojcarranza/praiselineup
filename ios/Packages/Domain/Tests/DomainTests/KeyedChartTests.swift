// what a key saved on a song is called after the name of the song's key was corrected, checked on Songbook hymns in every key: the same
// chords where only the name changed, the same name where the chords moved with it; a chart with a few chords changed in the same save; and
// the chart a drawing's note carries, its text too, read back and left out when it cannot be read or is licensed; a drawing on a bar after the
// row changed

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
        #expect(note.chart?.chordPro == hymn.chordPro)
        #expect(note.groups == drawn.groups)
    }

    /// Intent (PRD 6.6 rule 30): "Nobody in a group can change, delete or copy a licensed catalog song." A drawing's note is kept on phones and on
    /// the server by itself, so it holds none of such a song's words.
    @Test func aDrawingOnALicensedSongCarriesNoneOfItsText() throws {
        var licensed = holy("[G]Early in the [D]morning", key: "G")
        licensed.licence = SongLicence(licensor: "PraiseCharts")
        let layer = InkLayer(key: "G", capo: 0, lyricsOnly: false, groups: [InkGroup(anchor: InkAnchor(section: 0, line: 0, segment: 1), drawing: Data([1]))])
        let sent = try #require(layer.kept(on: licensed).noteBody)
        #expect(!sent.contains("morning"))
        #expect(InkLayer.note(in: sent)?.chart?.roots == KeyedChart(licensed).roots)
        #expect(layer.kept(on: licensed).named(on: licensed).groups == layer.groups)
    }

    /// A drawing on a bar follows its bar. Where words are written over the bars it goes by the line alone, since a bar is measured by its box.
    @Test func aDrawingOnABarFollowsItOnTheSongAsItIsNow() {
        func waltz(_ row: String) -> Song { Song(id: "holy", title: "Holy", artist: "", key: "D", time: "3/4", bpm: 80, chordPro: row) }
        let row = InkAnchor(section: 0, line: 0, segment: 0)
        let onG = InkGroup(anchor: row, drawing: Data([1]), word: InkWord(index: 1, x: 1, y: 1, letters: 2))
        let layer = InkLayer(key: "D", capo: 0, lyricsOnly: false, groups: [onG]).kept(on: waltz("[D] / / [G] / /"))
        #expect(layer.named(on: waltz("[A] / / [D] / / [G] / /")).groups.map(\.word?.index) == [2])
        #expect(layer.named(on: waltz("[D]Holy [G]holy")).groups == [InkGroup(anchor: row, drawing: Data([1]))])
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

    /// A note of an app from before the text was kept, or with a text this app cannot read, still says its key and chords.
    @Test(arguments: [#"{"key":"G","roots":[0,0,0,0,0,0,0,3,0,0,0,0]}"#, #"{"key":"G","roots":[0,0,0,0,0,0,0,3,0,0,0,0],"chordPro":5}"#])
    func aTextThatCannotBeReadIsNotKnown(_ chart: String) throws {
        let note = try #require(InkLayer.note(in: #"{"ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":\#(chart)}}"#))
        #expect(note.chart?.roots[7] == 3)
        #expect(note.chart?.chordPro == nil)
        #expect(note.chart?.words(on: holy("[G]Holy", key: "G")) == nil)
    }

    @Test(arguments: ["[]", "[1,2]", "[0,0,-1,0,0,0,0,0,0,0,0,0]", "[9223372036854775807,9223372036854775807,0,0,0,0,0,0,0,0,0,0]", #""many""#])
    func countsThatAreNotTwelveNumbersOfChordsAreReadAsNone(_ roots: String) throws {
        let body = #"{"ink":{"key":"G","capo":0,"lyricsOnly":false,"groups":[],"chart":{"key":"G","roots":\#(roots)}}}"#
        let note = try #require(InkLayer.note(in: body))
        #expect(note.chart?.roots == Array(repeating: 0, count: 12))
    }
}
