import XCTest

@testable import PraiseLineup

/// Intent (PRD 6.1 J, piece 2 acceptance): "Parser tests built from public-domain chord sheets put every chord over the right
/// syllable", "Labels such as Verse 1 and Chorus become sections. A line of chords alone, such as an intro, stays a chord line",
/// and "A pasted song with no title asks for one before it saves". The sheets are the public domain hymns as chord sheets lay them out.
@MainActor
final class ChordsAboveWordsTests: XCTestCase {
    static let amazingGrace = """
        Verse 1
        G       G7         C         G
        Amazing grace, how sweet the sound
        G            Em          D
        That saved a wretch like me
        """

    static let holyHolyHoly = """
        Intro
        D  G  D  A

        Verse 1
        D           G          D
        Holy, holy, holy! Lord God Almighty!
        Bm          G          A
        Early in the morning our song shall rise to Thee

        Chorus
        D     G     D     A            D
        Holy, holy, holy! Merciful and mighty!
        """

    func testEveryChordSitsOverTheSyllableItWasAbove() {
        let song = ChordPro.parse(ChordsAboveWords.convert(Self.amazingGrace).chordPro)
        XCTAssertEqual(song.sections.count, 1)
        XCTAssertEqual(song.sections[0].label, "Verse 1")
        let first = song.sections[0].lines[0]
        XCTAssertEqual(first.segments.compactMap(\.chord), ["G", "G7", "C", "G"])
        XCTAssertEqual(first.chordPro, "[G]Amazing [G7]grace, how [C]sweet the [G]sound")
        XCTAssertEqual(song.sections[0].lines[1].chordPro, "[G]That saved a [Em]wretch like [D]me")
    }

    func testLabelsBecomeSectionsAndAChordLineAloneStaysAChordLine() {
        let result = ChordsAboveWords.convert(Self.holyHolyHoly)
        XCTAssertTrue(result.unreadable.isEmpty)
        let sections = ChordPro.parse(result.chordPro).sections
        XCTAssertEqual(sections.map(\.label), ["Intro", "Verse 1", "Chorus"])
        XCTAssertEqual(sections[0].lines.count, 1)
        XCTAssertEqual(sections[0].lines[0].segments.compactMap(\.chord), ["D", "G", "D", "A"])
        XCTAssertEqual(sections[0].lines[0].lyrics.trimmingCharacters(in: .whitespaces), "")
        XCTAssertEqual(sections[1].lines[0].chordPro, "[D]Holy, holy, [G]holy! Lord [D]God Almighty!")
        XCTAssertEqual(sections[2].lines[0].segments.compactMap(\.chord), ["D", "G", "D", "A", "D"])
    }

    func testAChordPastTheEndOfTheWordsIsKept() {
        let song = ChordPro.parse(ChordsAboveWords.convert("G        C\nGrace").chordPro)
        XCTAssertEqual(song.sections[0].lines[0].segments.compactMap(\.chord), ["G", "C"])
        XCTAssertEqual(song.sections[0].lines[0].lyrics.trimmingCharacters(in: .whitespaces), "Grace")
    }

    func testLyricsAreNeverTakenForChords() {
        // "Am", "A" and "Dad" look like chord names, but a line with other words is lyrics.
        let result = ChordsAboveWords.convert("Am I the one\nDad and Bed")
        XCTAssertEqual(result.chordPro, "Am I the one\nDad and Bed\n")
        XCTAssertTrue(result.unreadable.isEmpty)
    }

    func testALineMostlyChordsButNotAllIsListedAndKept() {
        let result = ChordsAboveWords.convert("G  C  D  repeat\nAmazing grace")
        XCTAssertEqual(result.unreadable, ["G  C  D  repeat"])
        XCTAssertTrue(result.chordPro.contains("G  C  D  repeat"), "nothing the person pasted is dropped")
    }

    func testChordProPassesThroughUntouched() {
        let chordPro = "{title: Amazing Grace}\nA[G]mazing [G7]grace\n"
        XCTAssertEqual(ChordsAboveWords.convert(chordPro).chordPro, chordPro)
    }

    func testPastedSongWithoutATitleCannotSaveUntilItHasOne() {
        var draft = SongEditorDraft()
        draft.paste(replacing: ChordsAboveWords.convert(Self.amazingGrace).chordPro)
        draft.writers = "John Newton"
        draft.copyright = "Public domain"
        XCTAssertTrue(draft.hasChart)
        XCTAssertFalse(draft.isComplete, "no title yet")
        draft.title = "Amazing Grace"
        XCTAssertTrue(draft.isComplete)
        let song = draft.song(existing: nil, id: "typed-amazinggrace")
        XCTAssertEqual(song.chart.sections.first?.lines.first?.chordPro, "[G]Amazing [G7]grace, how [C]sweet the [G]sound")
    }

    func testRepastingReplacesTheChartInsteadOfAppendingToIt() {
        var draft = SongEditorDraft()
        draft.paste(replacing: ChordsAboveWords.convert(Self.amazingGrace).chordPro)
        draft.paste(replacing: ChordsAboveWords.convert(Self.holyHolyHoly).chordPro)
        XCTAssertFalse(draft.text.contains("Amazing"))
        XCTAssertTrue(draft.text.contains("Holy, holy"))
    }
}
