import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-783, the captain's ask): "songs I want to have a rules that always make the capital g of the word God. when importing or existing,
/// it should replace god into God." Decided on the card: the word itself, with 's or a hyphen; not gods, godly or godhead; credits stay as written.
final class GodRuleTests: XCTestCase {
    func testTheWordItselfWithAnApostropheOrHyphenGetsACapital() {
        XCTAssertEqual(GodRule.text("praise god, god's love, a god-fearing man"), "praise God, God's love, a God-fearing man")
    }

    func testOtherWordsAndOtherCasesStayAsWritten() {
        let kept = "gods godly godhead good Godfrey GOD God ungodly"
        XCTAssertEqual(GodRule.text(kept), kept)
    }

    func testAChordInsideTheWordDoesNotHideIt() {
        XCTAssertEqual(GodRule.chart("[G]Praise go[D]d, [C]god's [D]gods"), "[G]Praise Go[D]d, [C]God's [D]gods")
    }

    func testEachLineIsJudgedOnItsOwnWithWindowsOrOldMacLineBreaks() {
        let chart = "{title: Our god}\r\n{artist: god bless}\r\n{copyright: god inc}\r{start_of_verse: god verse}\r\n# god\n[G]thank god\r\n"
        XCTAssertEqual(
            GodRule.chart(chart), "{title: Our God}\r\n{artist: god bless}\r\n{copyright: god inc}\r{start_of_verse: god verse}\r\n# god\n[G]thank God\r\n")
        XCTAssertEqual(GodRule.chart("{start_of_verse: Verse 1}\r\n[G]thank god"), "{start_of_verse: Verse 1}\r\n[G]thank God")
    }

    func testChartChangesLyricsTitleSubtitleAndCommentOnly() {
        let chart = """
            {title: Our god}
            {subtitle: song of god}
            {artist: god bless}
            {copyright: god inc}
            {c: sing to god}
            {ci: sing to god}
            {cb: god is here}
            {comment_italic: god is near}
            {comment_box: god is good}
            {start_of_verse: god verse}
            # god note
            [G]thank god
            {end_of_verse}
            """
        XCTAssertEqual(
            GodRule.chart(chart),
            """
            {title: Our God}
            {subtitle: song of God}
            {artist: god bless}
            {copyright: god inc}
            {c: sing to God}
            {ci: sing to God}
            {cb: God is here}
            {comment_italic: God is near}
            {comment_box: God is good}
            {start_of_verse: god verse}
            # god note
            [G]thank God
            {end_of_verse}
            """)
    }

    func testASongAlwaysHoldsGodCapitalAtInitSetterAndDecode() throws {
        var song = Song(
            id: "a", title: "O god", artist: "god writer", key: "G", time: "4/4", bpm: 80, chordPro: "{title: O god}\n[G]my god", stageNote: "pray to god")
        XCTAssertEqual(song.title, "O God")
        XCTAssertEqual(song.artist, "god writer")
        XCTAssertEqual(song.chordPro, "{title: O God}\n[G]my God")
        XCTAssertEqual(song.stageNote, "pray to God")
        song.chordPro = "[C]oh god"
        song.title = "my god"
        song.stageNote = "god"
        XCTAssertEqual([song.chordPro, song.title, song.stageNote], ["[C]oh God", "my God", "God"])

        let saved = #"{"id":"b","title":"god","artist":"x","key":"G","time":"4/4","bpm":80,"chordPro":"[G]god is good"}"#
        let decoded = try JSONDecoder().decode(Song.self, from: Data(saved.utf8))
        XCTAssertEqual(decoded.title, "God")
        XCTAssertEqual(decoded.chordPro, "[G]God is good")
    }

    func testAnImportedTitleReadsWithACapital() {
        let chart = ChordPro.parse("{title: my god}\n[G]hello\n")
        let c = SongImport.chartCandidate(url: URL(fileURLWithPath: "/x/my.cho"), kind: .chordPro, chart: chart, saidKey: nil)
        XCTAssertEqual(c.title, "my God")
    }

    func testAnAddedChordOverGodStillFindsItsWordSavedBeforeTheRule() {
        let song = Song(id: "s", title: "S", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "[G]thank god")
        let line = song.chart.sections[0].lines[0]
        let offset = line.pieces(showingChords: true).first { $0.text.contains("God") }!.offset
        let added = AddedChord(sectionIndex: 0, lineIndex: 0, offset: offset, chord: "D", word: "god")
        let out = AddedChords.apply([added], to: song.chart.sections)
        XCTAssertEqual(out[0].lines[0].added[offset], "D")
    }
}
