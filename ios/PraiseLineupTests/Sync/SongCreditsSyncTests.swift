// a song's title, writers, copyright line and CCLI number after a save and the read of the server's answer, for every way a song comes
// into a library and every change that is not one of its credits

import ChordKit
import Foundation
import StarterSongs
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (docs/PRD.md, section 8 rule 2, which build plan rule R31 proves): "A song keeps its title, writers, copyright line and CCLI song
/// number." The group's other phones, and this one after its next read, hold what the server gave back. The songs below lost a writer, a
/// copyright line or the number there; the words each must keep are typed.
@MainActor @Suite(.serialized)
struct SongCreditsSyncTests {
    struct Made: Sendable, CustomTestStringConvertible {
        var name: String
        var title: String
        var writers: [String]
        var copyright: [String]
        var number: String?
        var song: @MainActor @Sendable () -> Song
        var testDescription: String { name }
    }

    struct Move: Sendable, CustomTestStringConvertible {
        var name: String
        var make: @MainActor @Sendable (Song) -> Song
        var testDescription: String { name }
    }

    /// A save and the read of its answer, by the app's own two functions; the server gives back what it got, trimmed.
    private static func synced(_ song: Song) -> Song {
        let state = SavedState()
        let body = state.songBody(song, baseVersion: nil)
        func words(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let answer = SongDTO(
            id: UUID(), starter: false, title: words(body.title), artist: words(body.artist), writers: words(body.writers), copyright: words(body.copyright),
            publisher: words(body.publisher), ccliSongNumber: body.ccliSongNumber, chordpro: body.chordpro, key: body.key, tempo: body.tempo,
            timeSignature: body.timeSignature ?? "4/4", stageNote: body.stageNote ?? "", feel: body.feel ?? "", countIn: body.countIn ?? true,
            archived: body.archived ?? false, version: 1)
        return state.song(from: answer, keeping: nil)
    }

    private static func edited(_ song: Song, _ change: (inout SongEditorDraft) -> Void) -> Song {
        var draft = SongEditorDraft(song: song)
        change(&draft)
        return draft.song(existing: song, id: song.id)
    }

    private static func imported(_ text: String, kind: ImportFileKind = .chordPro) -> Song {
        SongImport.textCandidate(url: URL(fileURLWithPath: "/holy.cho"), kind: kind, text: text, emptyProblem: "").song!
    }

    private static let several =
        "{title: Holy}\n{composer: Jane Writer}\n{lyricist: John Poet}\n{copyright: © 2024 Example Music}\n{copyright: © 2023 Second House}\n{ccli: 7014 123}\n[D]Holy is the [G]Lord"

    nonisolated static let songs = [
        Made(
            name: "a file with a composer and a lyricist", title: "Holy", writers: ["Jane Writer", "John Poet"],
            copyright: ["© 2024 Example Music", "© 2023 Second House"], number: "7014123"
        ) { imported(several) },
        Made(name: "a file with two artist lines and no copyright line", title: "Holy", writers: ["Jane Writer", "John Poet"], copyright: []) {
            imported("{title: Holy}\n{artist: Jane Writer}\n{meta: artist John Poet}\n[D]Holy is the [G]Lord")
        },
        Made(
            name: "a plain chord sheet", title: "Amazing grace", writers: ["John Newton", "Edwin Excell"], copyright: ["© 2024 Example Music"], number: "22025"
        ) {
            imported(
                "Amazing grace\nJohn Newton\nKey: G\nComposer: Edwin Excell\nCopyright: © 2024 Example Music\nCCLI: 22025\n\nG      C\nAmazing grace",
                kind: .document)
        },
        Made(
            name: "a song typed in the editor", title: "Holy", writers: ["Jane Writer", "John Poet"], copyright: ["© 2024 Example Music"], number: "1234567"
        ) {
            var draft = SongEditorDraft()
            draft.paste("{title: Holy}\n{composer: Jane Writer}\n{lyricist: John Poet}\n[D]Holy is the [G]Lord")
            draft.copyright = "© 2024 Example Music"
            draft.ccli = "1234567"
            return draft.song(existing: nil, id: "typed-holy")
        },
        Made(
            name: "a Songbook hymn", title: "All Hail the Power of Jesus' Name", writers: ["Edward Perronet (1779)", "CORONATION, Oliver Holden (1793)"],
            copyright: ["Public domain · Songbook"]
        ) { StarterLibrary.songs.first { $0.title.hasPrefix("All Hail the Power") }! },
        Made(
            name: "two songs combined", title: "Holy Grace", writers: ["Jane Writer", "John Newton"], copyright: ["© 2024 Example Music", "Public domain"],
            number: "1234567"
        ) {
            let first = imported("{title: Holy}\n{artist: Jane Writer}\n{copyright: © 2024 Example Music}\n{ccli: 1234567}\n[D]Holy is the [G]Lord")
            let second = imported("{title: Grace}\n{lyricist: John Newton}\n{copyright: Public domain}\n{ccli: 22025}\n[G]Amazing [C]grace")
            let picks = [first, second].map { Store.CombinePick(songID: $0.id, sectionIndex: 0) }
            return Store.combined(name: "Holy Grace", first: first, second: second, picks: picks, key: "D")
        },
    ]

    nonisolated static let moves = [
        Move(name: "one save") { $0 },
        Move(name: "a second save") { synced($0) },
        Move(name: "a new tempo") { song in edited(song) { $0.bpm = 99 } },
        Move(name: "a chord changed in the chart") { song in
            var song = song
            song.chordPro = song.chordPro.replacingOccurrences(of: "[G]", with: "[Em]")
            return song
        },
        Move(name: "an older version put back") { song in
            var song = song
            song.chordPro = "{title: Older}\n[D]Holy is the Lord"
            return song
        },
        Move(name: "a file saved and opened again") { try! JSONDecoder().decode(Song.self, from: JSONEncoder().encode($0)) },
        Move(name: "taken out of the library") { song in
            var song = song
            song.archived = true
            return song
        },
    ]

    @Test(arguments: songs, moves)
    func aSongKeepsItsCreditsOnTheServer(_ made: Made, after move: Move) {
        let song = made.song()
        let back = Self.synced(move.make(song))
        let printed = back.credits.joined(separator: "\n")
        #expect(back.title == made.title)
        #expect(back.artist == song.artist)
        for words in made.writers + made.copyright { #expect(printed.contains(words), "\(words) is gone from \(back.credits)") }
        #expect(CCLINumber.find(in: back.credits) == made.number)
    }

    /// The person changes one credit; the ones they left alone stay.
    @Test(arguments: songs)
    func aChangedWriterLeavesTheOtherCreditsAlone(_ made: Made) {
        let back = Self.synced(Self.edited(made.song()) { $0.writers = "New Name" })
        let printed = back.credits.joined(separator: "\n")
        #expect(back.credits.first == "New Name")
        for words in made.copyright { #expect(printed.contains(words), "\(words) is gone from \(back.credits)") }
        #expect(CCLINumber.find(in: back.credits) == made.number)
    }
}
