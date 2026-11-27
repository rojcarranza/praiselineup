import XCTest
@testable import PraiseLineup

/// The chord light on by itself for a timed chart, and following the recording that plays in Listen (PLS-706 part 5). The recording is the
/// real LRCLIB answer and chart of `ChordTimingTests`: a steady 118 BPM hymn whose lines start 16 beats apart from 8.88 s.
final class RecordingClockTests: XCTestCase {
    /// The clock of the chart timed from `lrc`, as Edit chart writes it, while the recording whose timed lyrics are `playing` plays.
    private func clock(text: String = ChordTimingTests.chart, lrc: String = ChordTimingTests.lrc, playing: String? = nil) throws -> RecordingClock {
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: lrc))))
        let beats = plan.lines.reduce(text) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }
        let song = ChordPro.parse(plan.order.map { ChordPro.settingOrder(in: beats, to: $0) } ?? beats)
        return try XCTUnwrap(RecordingClock(sections: song.sections, order: song.order, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: playing ?? lrc))))
    }

    /// The line at 33.69 s starts on beat 48, the one at 41.85 s on beat 64 (`ChordTimingTests.testTheChordsOfASungLineStartOnTheBarLineItsFirstWordFallsOn`).
    func testASecondWhereALineStartsIsTheBeatItsChordStarts() throws {
        let c = try clock()
        XCTAssertEqual(c.beat(atSecond: 33.69), 48, accuracy: 0.01)
        XCTAssertEqual(c.beat(atSecond: 41.85), 64, accuracy: 0.01)
    }

    /// Between the anchors at 25.48 s (beat 32) and 33.69 s (beat 48) the beat moves in a straight line, so 29.585 s is beat 40.
    func testBetweenTwoLinesTheBeatMovesInAStraightLine() throws {
        XCTAssertEqual(try clock().beat(atSecond: (25.48 + 33.69) / 2), 40, accuracy: 0.01)
    }

    /// Before the first line and after the last the song's own tempo goes on: 118 BPM is 0.508 s a beat, so two beats before 8.88 s is beat -2.
    func testBeforeTheFirstLineAndAfterTheLastTheTempoGoesOn() throws {
        let c = try clock()
        XCTAssertEqual(c.beat(atSecond: 8.88 - 2 * 60.0 / 118), -2, accuracy: 0.01)
        let last = try XCTUnwrap(c.anchors.last)
        XCTAssertEqual(c.beat(atSecond: last.second + 4 * 60.0 / 118), last.beat + 4, accuracy: 0.01)
    }

    /// A chart timed with an intro the recording plays twice (`ChordTimingTests.testAnIntroRowIsPlayedAgainUntilTheFirstSungChord`) plays the
    /// two bars of the intro row twice, so the first sung line, at 8.88 s, starts on beat 16 of the page's timeline, not on beat 8 of the
    /// chart as written. The clock reads the order the page plays, or the light trails the recording by the intro's rows.
    func testAnIntroThePlayOrderRepeatsCountsItsRowsAgain() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + ChordTimingTests.chart
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrc))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        let order = try XCTUnwrap(plan.order)
        XCTAssertEqual(order.prefix(2), ["Intro", "Intro"])
        let beats = plan.lines.reduce(text) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }
        let song = ChordPro.parse(ChordPro.settingOrder(in: beats, to: order))
        let clock = try XCTUnwrap(RecordingClock(sections: song.sections, order: song.order, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(clock.beat(atSecond: 8.88), 16, accuracy: 0.01)
        XCTAssertEqual(clock.beat(atSecond: 41.85), 80, accuracy: 0.01)
    }

    /// PLS-775: a chart that writes Verse 2 before the chorus the recording sings first is played in the recording's order
    /// (`ChordTimingTests.testAVerseWrittenBeforeTheChorusIsPlayedWhereTheRecordingSingsIt`), and the light follows the real recording,
    /// which drifts a little off the bar grid, in that order: the chorus's lines light their chords when they are sung, its first at 41.85 s
    /// (beat 64) and its fourth at 58.44 s (beat 96), not over half a second earlier, and Verse 2 lights at 81.99 s (beat 144).
    func testAChartPlayedInTheRecordingsOrderIsFollowedInThatOrder() throws {
        let c = try clock(text: ChordTimingTests.versesThenChorus, lrc: ChordTimingTests.lrcWithVerseTwoAndTheChorusAgain, playing: ChordTimingTests.fullLrc)
        XCTAssertEqual(c.beat(atSecond: 41.85), 64, accuracy: 0.01)
        XCTAssertEqual(c.beat(atSecond: 58.44), 96, accuracy: 0.01)
        XCTAssertEqual(c.beat(atSecond: 81.99), 144, accuracy: 0.01)
    }

    func testARecordingWithOtherWordsGivesNoClock() throws {
        let other = (0..<10).map { "[00:\(String(format: "%02d", $0 * 8)).00]Some other song sung here line \($0)" }.joined(separator: "\n")
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: other))
        XCTAssertNil(RecordingClock(sections: ChordPro.parse(ChordTimingTests.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
    }

    /// A chorus written twice, with beats typed only under the first copy, folds into a repeat of the first: the page's timeline plays the
    /// chorus at 20 beats both times, so at 60 BPM from 10 s the chorus is beats 0-20, the verse 20-28, the repeat 28-48 and the bridge 48-64.
    /// The bridge, sung at 58 s, is beat 48, and the chorus's second line in the repeat, sung at 48 s, is beat 28 + 10 = 38.
    func testAChorusWrittenTwiceCountsItsRepeatAsThePageDoes() throws {
        let chart = """
        {tempo: 60}
        {start_of_chorus: Chorus}
        [C]Alpha bravo charlie delta
        {x_beats: 10}
        [G]Echo foxtrot golf hotel
        {x_beats: 10}
        {end_of_chorus}
        {start_of_verse: Verse}
        [F]India juliet kilo lima
        {x_beats: 8}
        {end_of_verse}
        {start_of_chorus: Chorus}
        [C]Alpha bravo charlie delta
        [G]Echo foxtrot golf hotel
        {end_of_chorus}
        {start_of_verse: Bridge}
        [Am]Mike november oscar papa
        {x_beats: 8}
        [F]Quebec romeo sierra tango
        {x_beats: 8}
        {end_of_verse}
        """
        let lrc = """
        [00:10.00]Alpha bravo charlie delta
        [00:20.00]Echo foxtrot golf hotel
        [00:30.00]India juliet kilo lima
        [00:38.00]Alpha bravo charlie delta
        [00:48.00]Echo foxtrot golf hotel
        [00:58.00]Mike november oscar papa
        [01:06.00]Quebec romeo sierra tango
        """
        let c = try XCTUnwrap(RecordingClock(sections: ChordPro.parse(chart).sections, beatsPerBar: 4, tempo: 60, lyrics: try XCTUnwrap(TimedLyrics(lrc: lrc))))
        XCTAssertEqual(c.beat(atSecond: 58), 48, accuracy: 0.01)
        XCTAssertEqual(c.beat(atSecond: 48), 38, accuracy: 0.01)
    }

    private func timeline(_ text: String) throws -> ChordTimeline {
        try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(text).sections.anchoredToChart, beatsPerBar: 4))
    }

    /// Timing a chart from a recording leaves its last timed chord's line with the guess, so three in four lines with beats is timed.
    func testAChartWhoseChordLinesMostlyHaveBeatsIsTimed() throws {
        let three = "{tempo: 100}\n[C]One [G]two\n{x_beats: 4 4}\n[F]Three four\n{x_beats: 8}\n[G]Five six\n{x_beats: 8}\n[C]Seven eight"
        XCTAssertTrue(try timeline(three).isTimed)
        XCTAssertFalse(try timeline("{tempo: 100}\n[C]One [G]two\n{x_beats: 4 4}\n[F]Three four\n{x_beats: 8}\n[C]Seven eight").isTimed)
    }

    func testAChartWhoseChordLinesAllHaveBeatsIsTimed() throws {
        let timed = try timeline("{tempo: 100}\n[C]One [G]two\n{x_beats: 4 4}\n[F]Three four\n{x_beats: 8}")
        XCTAssertTrue(timed.isTimed)
        XCTAssertTrue(try timeline("{start_of_verse: Intro}\n| [C] / / / | [G] / / / |\n{end_of_verse}").isTimed)
    }

    func testAChordLineWhoseBeatsAreGuessedFromItsWordsIsNotTimed() throws {
        XCTAssertFalse(try timeline("{tempo: 100}\n[C]One [G]two\n{x_beats: 4 4}\n[F]Three four").isTimed)
        XCTAssertFalse(try timeline(ChordTimingTests.chart).isTimed)
    }

    func testTheLightStartsOnForATimedSongAndOffForOthers() {
        XCTAssertTrue(SongPrefs().lightOn(timed: true))
        XCTAssertFalse(SongPrefs().lightOn(timed: false))
    }

    func testAChoiceOfThePersonStaysWhateverTheChart() {
        var off = SongPrefs(); off.light = false
        XCTAssertFalse(off.lightOn(timed: true))
        var on = SongPrefs(); on.light = true
        XCTAssertTrue(on.lightOn(timed: false))
    }

    /// A store saved before the choice existed reads Auto-scroll as it was: on stays on, and the plain default off does not turn the light off for a timed song.
    func testAStoreSavedBeforeTheChoiceKeepsItsAutoScroll() throws {
        let old = try JSONDecoder().decode(SongPrefs.self, from: JSONEncoder().encode(SongPrefs()))
        XCTAssertNil(old.light)
        var scrolled = SongPrefs(); scrolled.autoScroll = true
        XCTAssertTrue(scrolled.lightOn(timed: false))
    }
}
