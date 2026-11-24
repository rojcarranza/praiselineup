import XCTest
@testable import PraiseLineup

/// Timing a chart's chords from a recording's timed lyrics (PLS-706 part 2: "time each chord from the Listen recording's LRCLIB timed
/// lyrics"). The lyrics are the first ten lines of a real LRCLIB answer for a studio recording of the hymn "Great Is Thy Faithfulness", whose
/// words are in the public domain; it holds a steady 118 BPM, so its lines start 16 beats (four bars of 4/4) apart.
final class ChordTimingTests: XCTestCase {
    static let lrc = """
    [00:08.88]Great is Thy faithfulness, O God my Father
    [00:17.30]There is no shadow of turning with Thee
    [00:25.48]Thou changest not, Thy compassions they fail not
    [00:33.69]As Thou hast been Thou forever will be
    [00:41.85]Great is Thy faithfulness
    [00:46.04]Great is Thy faithfulness
    [00:50.29]Morning by morning new mercies I see
    [00:58.44]All I have needed Thy hand hath provided
    [01:06.51]Great is Thy faithfulness, Lord, unto me
    [01:21.99]Pardon for sin and a peace that endureth
    """

    /// The hymn with chords of the kind a church chart holds, at the song's tempo.
    static let chart = """
    {title: Great Is Thy Faithfulness}
    {key: D}
    {tempo: 118}
    {time: 4/4}
    {start_of_verse: Verse 1}
    [D]Great is Thy faith[G]fulness, O God my [D]Father
    There is no [A]shadow of turning with [D]Thee
    [D]Thou changest not, Thy [G]compassions they [A]fail not
    [D]As Thou hast been [A]Thou for[D]ever will be
    {end_of_verse}
    {start_of_chorus: Chorus}
    [G]Great is Thy faithfulness
    [D]Great is Thy faithfulness
    [A]Morning by morning new [D]mercies I see
    [G]All I have needed Thy [D]hand hath pro[A]vided
    [G]Great is Thy faith[D]fulness, Lord, un[A]to [D]me
    {end_of_chorus}
    """

    private func plan(_ text: String? = nil) throws -> ChordTiming.Plan {
        let song = ChordPro.parse(text ?? Self.chart)
        return try XCTUnwrap(ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: Self.lrc))))
    }

    /// The chart with the plan's beats written into it, as Edit chart does, and the timeline the click then plays.
    private func timeline(_ plan: ChordTiming.Plan, of text: String? = nil) throws -> ChordTimeline {
        let written = plan.lines.reduce(text ?? Self.chart) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }
        return try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(written).sections.anchoredToChart(collapsing: false), beatsPerBar: 4))
    }

    func testLRCReadsStampsOffsetAndSkipsOtherTags() throws {
        let read = try XCTUnwrap(TimedLyrics(lrc: "[ar:Someone]\n[offset:500]\n[01:02.50][02:00]La la\n[00:10]Hello there"))
        XCTAssertEqual(read.lines, [.init(start: 9.5, text: "Hello there"), .init(start: 62, text: "La la"), .init(start: 119.5, text: "La la")])
        XCTAssertNil(TimedLyrics(lrc: "[ti:Only a title]\n[00:05.00]"))
        XCTAssertNil(TimedLyrics(lrc: "plain words with no stamps"))
    }

    func testAWordIsSungSomewhereBetweenItsLineAndTheNext() throws {
        let words = try XCTUnwrap(TimedLyrics(lrc: "[00:10.00]one two three four\n[00:20.00]five")).words
        XCTAssertEqual(words.map(\.text), ["one", "two", "three", "four", "five"])
        XCTAssertEqual(words[0].start, 10, accuracy: 0.001)
        // Five syllables in "one two three four" at no more than 0.42 s each: the rest of the 10 s gap is not singing.
        XCTAssertEqual(words[3].start, 10 + 0.42 * 4 * 3 / 4, accuracy: 0.001)
        XCTAssertEqual(words[4].start, 20, accuracy: 0.001)
    }

    private func start(_ t: ChordTimeline, section: Int, line: Int, segment: Int = 0) -> Int? {
        t.entries.first { $0.anchor == InkAnchor(section: section, line: line, segment: segment) }?.start
    }

    /// A chord at a line's first word starts on the bar line the word falls on. The recording is at 118 BPM, 0.508 s a beat, and its first line
    /// starts at 8.88 s, so a line at 25.48 s is (25.48 - 8.88) / 0.508 = 32.7 beats in, which is beat 32 (a bar line, within a beat of it);
    /// 33.69 s is 48.8 beats (48); 41.85 s is 64.9 (64); 46.04 s is 73.1 (72); 50.29 s is 81.4 (80).
    func testTheChordsOfASungLineStartOnTheBarLineItsFirstWordFallsOn() throws {
        let t = try timeline(plan())
        XCTAssertEqual(start(t, section: 0, line: 0), 0)
        XCTAssertEqual(start(t, section: 0, line: 2), 32)
        XCTAssertEqual(start(t, section: 0, line: 3), 48)
        XCTAssertEqual(start(t, section: 1, line: 0), 64)
        XCTAssertEqual(start(t, section: 1, line: 1), 72)
        XCTAssertEqual(start(t, section: 1, line: 2), 80)
    }

    /// "There is no shadow..." (17.3 s) with no chord plays as the guess for its words, and the beats before it shrink to leave the next line on beat 32.
    func testALineWithNoChordKeepsTheNextLineOnItsBarLine() throws {
        let chordless = Self.chart.replacingOccurrences(of: "There is no [A]shadow of turning with [D]Thee", with: "There is no shadow of turning with Thee")
        let t = try timeline(plan(chordless), of: chordless)
        XCTAssertEqual(start(t, section: 0, line: 2), 32)
        XCTAssertEqual(start(t, section: 0, line: 3), 48)
    }

    /// The chart's intro bars, which have no words, are stretched to the bars before the first sung chord: it starts (8.88 s - 0.78 s into the first
    /// bar, 2.03 s a bar) 4 bars in, so the two chords of "| [D] | [G] |" take two bars each.
    func testIntroRowsFillTheBarsBeforeTheFirstSungChord() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let plan = try plan(text)
        XCTAssertEqual(plan.introBars, 4)
        let t = try timeline(plan, of: text)
        XCTAssertEqual(t.entries.prefix(2).map(\.beats), [8, 8])
        XCTAssertEqual(start(t, section: 1, line: 0), 16, "the verse's first chord")
    }

    /// A word alone is as likely a coincidence: only words in a run of three that match in both texts give a second.
    func testOnlyARunOfMatchingWordsIsTrusted() {
        func sung(_ words: [String]) -> [TimedLyrics.Word] { words.enumerated().map { TimedLyrics.Word(text: $1, start: Double($0)) } }
        let chart = ["great", "is", "thy", "faithfulness", "o", "god"]
        XCTAssertEqual(ChordTiming.trustedSeconds(chart: chart, sung: sung(["great", "day", "thy", "kingdom", "o", "lord"])), [:], "words apart")
        XCTAssertEqual(ChordTiming.trustedSeconds(chart: chart, sung: sung(["x", "great", "is", "thy", "y"])), [0: 1, 1: 2, 2: 3], "a run of three")
    }

    func testAChartThatTheRecordingDoesNotMatchIsLeftAlone() throws {
        let other = try XCTUnwrap(TimedLyrics(lrc: "[00:01.00]Completely different words here\n[00:12.00]Nothing the chart says at all\n[00:20.00]More of them"))
        XCTAssertNil(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: other))
        XCTAssertNil(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 0, lyrics: try XCTUnwrap(TimedLyrics(lrc: Self.lrc))))
    }

    /// Lyrics that stop after the verse time the verse's chords and leave the chorus, which they never reach, as it was.
    func testLinesTheRecordingNeverReachesAreNotChanged() throws {
        let verseOnly = try XCTUnwrap(TimedLyrics(lrc: Self.lrc.split(separator: "\n").prefix(4).joined(separator: "\n")))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: verseOnly))
        XCTAssertEqual(Set(plan.lines.map(\.section)), [0])
        XCTAssertLessThan(plan.timed, plan.chords)
    }
}
