import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1001, the bug this fixes): players write the minor keys on C sharp and G sharp as C♯m and G♯m, and the app named them D♭m and A♭m
/// (eight and seven flats) wherever it named or saved a key, and spelled a chart moved there from D♭ or A♭. Expected names and chords are written
/// by hand from the key signatures and from We Three Kings' chart (Em, Bm, G, D, B7).
@MainActor
final class MinorKeySpellingTests: XCTestCase {
    private let kingsChords = ["Em", "Bm", "G", "D", "B7"]

    func testTheMinorKeysAreNamedAsPlayersWriteThem() {
        XCTAssertEqual(KeyNames.names(like: "Em"), ["Cm", "C♯m", "Dm", "E♭m", "Em", "Fm", "F♯m", "Gm", "G♯m", "Am", "B♭m", "Bm"])
        // A chart's own spelling and the spelling an older version saved read the same way.
        for written in ["C#m", "C♯m", "Dbm", "D♭m"] { XCTAssertEqual(KeyNames.normalized(written), "C♯m", written) }
        for written in ["G#m", "G♯m", "Abm", "A♭m"] { XCTAssertEqual(KeyNames.normalized(written), "G♯m", written) }
        // The major keys on those notes keep their flats.
        XCTAssertEqual(KeyNames.normalized("C#"), "D♭")
        XCTAssertEqual(KeyNames.normalized("G#"), "A♭")
    }

    func testAPersonsKeyOnCSharpOrGSharpSpellsTheChartFromThatKey() throws {
        let store = Store(directory: nil)
        let kings = try XCTUnwrap(store.song("three-kings"))
        XCTAssertEqual(kings.key, "Em", "We Three Kings is not written in the key this test expects")
        func shown() -> (key: String, chords: [String]) {
            let key = kings.chartKey(store.prefs(kings.id))
            return (key, kingsChords.map(ChordDisplay(writtenKey: kings.key, key: key).name(for:)))
        }
        // Saved as D♭m and A♭m by an older version.
        store.update(kings.id) { $0.key = "D♭m" }
        XCTAssertEqual(shown().key, "C♯m")
        XCTAssertEqual(shown().chords, ["C♯m", "G♯m", "E", "B", "G♯7"])
        store.update(kings.id) { $0.key = "A♭m" }
        XCTAssertEqual(shown().key, "G♯m")
        XCTAssertEqual(shown().chords, ["G♯m", "D♯m", "B", "F♯", "D♯7"])
        // Capo 3 on a song in E minor plays the shapes of C sharp minor.
        XCTAssertEqual(capoDescription(key: "Em", capo: 3), "Capo 3: play C♯m shapes, sounds in Em")
    }

    func testATeamKeySavedAsAFlatMinorNameSpellsTheSetlistChartWithSharps() throws {
        let store = Store(directory: nil)
        let library = try XCTUnwrap(store.song("three-kings"))
        let sunday = store.nextDate.id
        var lineup = store.lineup(for: sunday)
        lineup.entries.append(LineupEntry(songID: library.id, key: "A♭m"))
        store.saveLineup(lineup, for: sunday)
        let played = try XCTUnwrap(store.lineup.first { $0.id == library.id })
        XCTAssertEqual(played.key, "G♯m", "the setlist and stage mode name the team's key with flats")
        XCTAssertEqual(Set(played.chart.chords), ["G#m", "D#m", "B", "F#", "D#7"], "the date's chart is not spelled from G sharp")
    }

    func testASongSavedInAFlatMinorKeyByAnOlderVersionReadsInSharps() throws {
        let saved = #"""
            {"id": "own-1", "title": "What Wondrous Love Is This", "artist": "Traditional", "key": "A♭m", "time": "3/4", "bpm": 92,
             "chordPro": "{start_of_verse: Verse 1}\n[G#m]What wondrous love is [B]this, O my [F#]soul, O my [G#m]soul\n{end_of_verse}"}
            """#
        let song = try JSONDecoder().decode(Song.self, from: Data(saved.utf8))
        XCTAssertEqual(song.key, "G♯m")
    }

    func testASingersKeyOnCSharpIsNamedAndWrittenWithASharp() {
        let song = Song(
            id: "x", title: "We Three Kings", artist: "John Henry Hopkins Jr.", key: "Em", time: "3/4", bpm: 96,
            chordPro: "{title: We Three Kings}\n{key: Em}\n{x_singer_key: Anna Visser: Dbm}\n\n[Em]We three kings of [B7]Orient [Em]are"
        )
        XCTAssertEqual(song.singerKeys.first?.key, "C♯m")
        XCTAssertEqual(song.singerKeys.first?.directive, "{x_singer_key: Anna Visser: C#m}")
        let options = SongEditorDraft(song: song).singerKeyOptions
        XCTAssertTrue(options.contains("C♯m") && options.contains("G♯m"), "the editor does not offer C♯m and G♯m as a singer's key: \(options)")
        XCTAssertFalse(options.contains("D♭m") || options.contains("A♭m"), "the editor offers a singer a key with seven or eight flats: \(options)")
    }

    func testAChartInCSharpMinorIsFiledUnderThatMinorKey() throws {
        let sheet = """
            {title: What Wondrous Love Is This}
            {key: C#m}

            {start_of_verse: Verse 1}
            [C#m]What wondrous love is [E]this, O my [B]soul, O my [C#m]soul
            {end_of_verse}

            """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pl-import-\(UUID().uuidString)-wondrous-love.cho")
        try sheet.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let imported = try XCTUnwrap(SongImport.candidate(for: url).song)
        XCTAssertEqual(imported.key, "C♯m", "an imported sheet in C sharp minor is filed under another key")

        // Typed into the song editor: the key and the recording's key keep their minor on the field and in the saved chart.
        var draft = SongEditorDraft()
        draft.text = "{title: What Wondrous Love Is This}\n{key: G#m}\n{original_key: C#m}\n\n[G#m]What wondrous love is [B]this"
        draft.textChanged()
        XCTAssertEqual(draft.key, "G♯m")
        let saved = draft.song(existing: nil, id: "typed-x")
        XCTAssertEqual(saved.key, "G♯m")
        XCTAssertEqual(saved.chart.meta["key"], "G#m")
        XCTAssertEqual(saved.originalKey, "C♯m")
    }

    func testTheKeyFinderNamesARecordingInCSharpMinor() throws {
        let chart = KeyFinder.profile(of: ChordPro.parse("[Em]We three kings of [B7]Orient [Em]are, [D]bearing gifts we [G]traverse a[B7]far"))
        let heard = KeyFinder.profile(of: ChordPro.parse("[C#m]We three kings of [G#7]Orient [C#m]are, [B]bearing gifts we [E]traverse a[G#7]far"))
        let found = try XCTUnwrap(KeyFinder.estimate(heard: heard, chart: chart, writtenKey: "Em"))
        XCTAssertEqual(found.best.key, "C♯m")
    }
}
