// what counts as a teammate's change under an open editor (`SongEditorOpeningTests`, Swift Testing: any one thing a teammate can change in a
// song, with a version read when the editor opened or none yet, for the song editor and Edit chart; a song they removed; and a person's own
// save, read back from the server, which is never one)

import ChordKit
import Domain
import Foundation
import Testing

@testable import PraiseLineup

/// Intent (issue #1485, and PRD 6.6 rule 21): "A save never replaces a teammate's version of a song that the person who saved was not shown."
/// A save sends the song whole, so whatever a teammate changed since the editor opened makes its Save ask. A leader's own save is never
/// asked about (SongSync.tla, AsksAboutOthers).
@Suite struct SongEditorOpeningTests {
    /// A group's song as the server holds it.
    private static let held = SongDTO(
        id: UUID(uuidString: "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03")!, starter: false, title: "Blessed Assurance", artist: "Fanny Crosby",
        writers: "Fanny Crosby", copyright: "Public domain", publisher: "", ccliSongNumber: "22324",
        chordpro: "{title: Blessed Assurance}\n[D]Blessed as[G]surance, [D]Jesus is mine", key: "D", tempo: 76, timeSignature: "4/4",
        stageNote: "Hold the last bar", feel: "Swung", countIn: true, archived: false, version: 1)

    /// Each thing a teammate can change in a song. The writers never change alone: the app takes them from the chart or the artist, and shows
    /// them as the artist where there is none.
    enum Change: CaseIterable {
        case title, artist, artistCleared, copyright, ccli, chart, key, tempo, time, stageNote, feel, countIn, archived

        fileprivate func made(to song: SongDTO) -> SongDTO {
            var song = song
            switch self {
            case .title: song.title = "Blessed Assurance (Jesus is mine)"
            case .artist: song.artist = "Fanny Crosby and Phoebe Knapp"
            case .artistCleared: (song.artist, song.writers) = ("", "Fanny Crosby, Phoebe Knapp")
            case .copyright: song.copyright = "© 2026 Harbour Songs"
            case .ccli: song.ccliSongNumber = "7012345"
            case .chart: song.chordpro += "\n[A]Oh, what a foretaste"
            case .key: song.key = "E"
            case .tempo: song.tempo = 84
            case .time: song.timeSignature = "9/8"
            case .stageNote: song.stageNote = ""
            case .feel: song.feel = "Straight"
            case .countIn: song.countIn = false
            case .archived: song.archived = true
            }
            song.version += 1
            return song
        }
    }

    @Test(arguments: Change.allCases, [1, nil])
    func anyOneThingATeammateChangedIsAskedAbout(change: Change, readWhenOpened: Int?) {
        let opened = SavedState.song(from: Self.held)
        let theirs = change.made(to: Self.held)
        let now = SavedState.song(from: theirs, keeping: opened)
        #expect(SongEditorOpening(song: opened, version: readWhenOpened).isBehind(stored: now, version: theirs.version))

        var session = ChartEditSession(song: opened, marks: [], scope: .all, base: readWhenOpened)
        let edited = session.changeChord(ChartChordTarget(anchor: InkAnchor(section: 0, line: 0, segment: 0), chord: "D", offset: 0), to: "Bm")
        #expect(edited)
        #expect(session.save(stored: now, version: theirs.version) == .conflict)
    }

    @Test func aGroupsSongATeammateRemovedIsAskedAbout() {
        let opened = SavedState.song(from: Self.held)
        #expect(SongEditorOpening(song: opened, version: 1).isBehind(stored: nil, version: nil))
        var own = opened
        own.own = true
        #expect(!SongEditorOpening(song: own, version: nil).isBehind(stored: nil, version: nil), "no teammate can remove a person's own song")
        let typed = Song(id: "typed-1", title: "Harbour Light", artist: "", key: "G", time: "4/4", bpm: 72, chordPro: "[G]Light")
        #expect(!SongEditorOpening(song: typed, version: nil).isBehind(stored: nil, version: nil), "the server does not hold it yet")
    }

    @Test func aSongNobodyChangedIsNotAskedAbout() {
        let opened = SavedState.song(from: Self.held)
        #expect(!SongEditorOpening(song: opened, version: 1).isBehind(stored: opened, version: 1))
        #expect(!SongEditorOpening(song: opened, version: nil).isBehind(stored: opened, version: nil), "the server does not hold it yet")
        #expect(!SongEditorOpening(song: opened, version: nil).isBehind(stored: opened, version: 1), "it does now, and says the same")
    }

    /// Songs the server's copy spells another way than the phone sent them: it trims words, and the phone reads the writers as the artist
    /// where there is none, and the CCLI number as a credit line.
    private static let ownSongs =
        SampleGroup.songs + [
            Song(id: "typed-1", title: " Harbour Light ", artist: "", key: "G", time: "4/4", bpm: 72, chordPro: "{lyricist: Ruth Jansen}\n[G]Light"),
            Song(
                id: "typed-2", title: "Harbour Light", artist: "Ruth Jansen ", key: "Gb", time: "6/8", bpm: 72, credits: ["Harbour Songs"],
                chordPro: "{ccli: 7012345}\n[Gb]Light", stageNote: "", feel: "Slow", countInBars: 2),
            Song(
                id: "typed-3", title: "Harbour Light", artist: "", key: "G", time: "4/4", bpm: 72, credits: ["Ruth Jansen", "© 2026 Harbour Songs "],
                chordPro: "[G]Light", countInBars: 0),
        ]

    @Test(arguments: ownSongs)
    func aPersonsOwnSaveReadBackIsNotAskedAbout(sent: Song) throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(SavedState.songBody(sent, baseVersion: 1))) as? [String: Any])
        for word in ["title", "artist", "writers", "copyright"] {
            json[word] = (json[word] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let answer = storedSong(from: try JSONSerialization.data(withJSONObject: json), id: "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03", version: 2)
        let stored = SavedState.song(from: try #require(APIClient.decode(SongDTO.self, from: Data(answer.utf8))), keeping: sent)
        #expect(!SongEditorOpening(song: sent, version: 1).isBehind(stored: stored, version: 2))
    }
}
