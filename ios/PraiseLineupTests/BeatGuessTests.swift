import XCTest
@testable import PraiseLineup

/// Songs with no beats entered get beats guessed from the words (PLS-489 piece 2): a beat for each syllable, each line scaled to whole bars,
/// shown in the song editor for the person to correct.
final class BeatGuessTests: XCTestCase {
    private func guess(_ text: String, bar: Int = 4) -> [Int]? { BeatGuess.beats(for: ChartLineModel(text), beatsPerBar: bar) }

    func testSyllablesOfCommonLyrics() {
        let cases: [(String, Int)] = [("Amazing grace", 4), ("how sweet the sound", 4), ("wretch like me", 3), ("saved", 1), ("Almighty", 3), ("Hallelujah", 4),
                                      ("love", 1), ("table", 2), ("rejoice", 2), ("Jesus", 2), ("Lord God", 2)]
        for (words, expected) in cases { XCTAssertEqual(BeatGuess.syllables(in: words, endsWord: true), expected, words) }
    }

    func testAChordCuttingAWordKeepsEveryVowelGroupItCuts() {
        XCTAssertEqual(BeatGuess.syllables(under: ChartLineModel("He[G]llo")), [2], "He and llo are hello's two syllables")
        XCTAssertEqual(BeatGuess.syllables(under: ChartLineModel("A[G]mazing [D]grace")), [3, 1])
    }

    func testALineFillsWholeBarsAndSplitsByTheSyllablesUnderEachChord() {
        // 5 + 3 syllables fill two bars of 4: the beats follow the syllables.
        XCTAssertEqual(guess("A[G]mazing grace, how [D]sweet the sound"), [5, 3])
        // 3 syllables under G, 1 under D: 4 syllables is one bar, split in proportion.
        XCTAssertEqual(guess("[G]Lord of all [D]hosts"), [3, 1])
        // 5 syllables fill two bars of 4.
        let five = guess("[G]Holy, holy, [D]holy, [C]Lord") ?? []
        XCTAssertEqual(five.reduce(0, +) % 4, 0)
        XCTAssertEqual(five.reduce(0, +), 8)
        // In 3/4 the same eight syllables fill three bars.
        XCTAssertEqual(guess("A[G]mazing grace, how [D]sweet the sound", bar: 3)?.reduce(0, +), 9)
    }

    func testEveryChordGetsABeatAndALineWithoutWordsPlaysABarAChord() throws {
        XCTAssertEqual(guess("[G] [D] [C]"), [4, 4, 4])
        let tight = try XCTUnwrap(guess("[G][D][C][Am][F]Go"))
        XCTAssertTrue(tight.allSatisfy { $0 >= 1 })
        XCTAssertEqual(tight.reduce(0, +) % 4, 0)
        XCTAssertNil(guess("no chords at all"))
    }

    func testAnUntimedSongNowHasATimelineAndEnteredBeatsStillWin() throws {
        let text = "{start_of_verse: Verse 1}\nA[G]mazing [G7]grace, how [C]sweet the [G]sound\nThat [G]saved a [Em]wretch like [D]me\n{x_beats: 3 6 3}\n{end_of_verse}"
        let t = try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(text).sections.anchoredToChart, beatsPerBar: 3))
        let first = t.entries.prefix(4).map(\.beats)
        XCTAssertEqual(first.reduce(0, +) % 3, 0, "the guessed line is whole bars")
        XCTAssertEqual(t.entries.suffix(3).map(\.beats), [3, 6, 3], "entered beats are kept")
        XCTAssertNil(ChordTimeline(sections: ChordPro.parse("just words").sections.anchoredToChart, beatsPerBar: 4))
    }

    func testTheEditorShowsTheGuessAsNotEnteredUntilThePersonCorrectsIt() {
        var draft = SongEditorDraft()
        draft.time = "4/4"
        draft.text = "{start_of_verse}\n[G]Lord of all [D]hosts\n{end_of_verse}"
        XCTAssertEqual(draft.beatsLines.map(\.beats), [[3, 1]])
        XCTAssertFalse(draft.beatsLines[0].entered, "a guess is not saved text until the person sets a chord")
        draft.setBeats(section: 0, line: 0, chord: 1, to: 2)
        XCTAssertEqual(draft.beatsLines[0].beats, [3, 2], "the other chord keeps the guess")
        XCTAssertTrue(draft.beatsLines[0].entered)
        draft.clearBeats(section: 0, line: 0)
        XCTAssertEqual(draft.beatsLines[0].beats, [3, 1], "clearing goes back to the guess")
    }
}
