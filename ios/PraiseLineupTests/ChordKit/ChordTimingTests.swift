import XCTest

@testable import ChordKit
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

    /// The whole of that LRCLIB answer: after the chorus the recording sings a second verse, then the chorus again, and the chorus's lines a third time at the end.
    static let fullLrc =
        lrc + """

            [01:30.05]Thine own dear presence to cheer and to guide
            [01:38.02]Strength for today and bright hope for tomorrow
            [01:46.12]Blessings all mine, with ten thousand beside
            [01:54.24]Great is Thy faithfulness
            [01:58.48]Great is Thy faithfulness
            [02:02.54]Morning by morning new mercies I see
            [02:10.68]All I have needed Thy hand hath provided
            [02:18.74]Great is Thy faithfulness
            [02:22.94]Great is Thy faithfulness
            [02:27.09]Great is Thy faithfulness, Lord, unto me
            """

    /// The same recording where the chorus is sung a second time instead of the verse that follows: the chorus's five lines again, 40.68 s after the
    /// first time (80 beats at 118 BPM, so the second time starts on a bar line).
    static var lrcWithTheChorusTwice: String {
        let lines = lrc.split(separator: "\n").prefix(9).map(String.init)
        return (lines + shifted(lines.suffix(5).joined(separator: "\n"), by: 40.68).split(separator: "\n").map(String.init)).joined(separator: "\n")
    }

    /// `text` with every stamp `seconds` later.
    static func shifted(_ text: String, by seconds: Double) -> String {
        text.split(separator: "\n").map { line in
            let t = Double(line.dropFirst().prefix(2))! * 60 + Double(line.dropFirst(4).prefix(5))! + seconds
            return String(format: "[%02d:%05.2f]", Int(t) / 60, t - Double(Int(t) / 60 * 60)) + line.dropFirst(10)
        }.joined(separator: "\n")
    }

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

    /// The hymn's second verse, as a chart writes it.
    static let verseTwo = """
        {start_of_verse: Verse 2}
        [D]Pardon for sin and a [G]peace that en[D]dureth
        [D]Thine own dear [A]presence to cheer and to [D]guide
        [D]Strength for today and [G]bright hope for to[A]morrow
        [G]Blessings all mine, with ten thousand [D]beside
        {end_of_verse}
        """

    /// The recording's verse and chorus, then the second verse and the chorus again. Verse 2's lines are placed 16 beats apart on the bar grid
    /// from 82.71 s (144 beats in), not at the recording's own times, which drift off it, and the chorus's second time is 73.22 s (144 beats) after
    /// its first, on the bar line that verse ends on, so the chorus is sung again 208 beats in.
    static var lrcWithVerseTwoAndTheChorusAgain: String {
        let sung = lrc.split(separator: "\n").prefix(9).map(String.init)
        let verseTwo = [
            "[01:22.71]Pardon for sin and a peace that endureth", "[01:30.85]Thine own dear presence to cheer and to guide",
            "[01:38.98]Strength for today and bright hope for tomorrow", "[01:47.12]Blessings all mine, with ten thousand beside",
        ]
        return (sung + verseTwo + shifted(sung.suffix(5).joined(separator: "\n"), by: 73.22).split(separator: "\n").map(String.init)).joined(separator: "\n")
    }

    /// The chart with both verses written before the one chorus.
    static var versesThenChorus: String {
        chart.replacingOccurrences(of: "{start_of_chorus: Chorus}", with: verseTwo + "\n{start_of_chorus: Chorus}")
    }

    /// The chart with the chorus written before the verse the recording sings first.
    static var chorusFirst: String {
        let verse = chart.range(of: "{start_of_verse: Verse 1}")!.lowerBound
        let chorus = chart.range(of: "{start_of_chorus: Chorus}")!.lowerBound
        return chart[..<verse] + chart[chorus...] + "\n" + chart[verse..<chorus]
    }

    /// The chart with the plan's beats and play order written into it, as Edit chart does.
    private func written(_ plan: ChordTiming.Plan, of text: String? = nil) -> String {
        let beats = plan.lines.reduce(text ?? Self.chart) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }
        return plan.order.map { ChordPro.settingOrder(in: beats, to: $0) } ?? beats
    }

    /// The timeline the click plays for the chart the plan is written into.
    private func timeline(_ plan: ChordTiming.Plan, of text: String? = nil) throws -> ChordTimeline {
        let song = ChordPro.parse(written(plan, of: text))
        return try XCTUnwrap(ChordTimeline(sections: song.sections.anchoredToChart.playing(in: song.order), beatsPerBar: 4))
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
        // Four syllables in "one two three four" at no more than 0.42 s each (too few lines to tell this recording's pace): the rest of the 10 s gap is not singing.
        XCTAssertEqual(words[3].start, 10 + 0.42 * 4 * 3 / 4, accuracy: 0.001)
        XCTAssertEqual(words[4].start, 20, accuracy: 0.001)
    }

    /// A slow recording is sung over the time between its lines, not squeezed into 0.42 s a syllable: four lines of 11 syllables 8 s apart come
    /// to 0.73 s a syllable, so a line's last word is sung late in its gap.
    func testASlowRecordingsLinesAreSungOverTheirGaps() throws {
        let lines = (0..<4).map { "[00:\(String(format: "%02d", $0 * 8)).00]la la la la la la la la la la la" }
        let slow = try XCTUnwrap(TimedLyrics(lrc: lines.joined(separator: "\n")))
        XCTAssertEqual(slow.secondsPerSyllable, 8.0 / 11, accuracy: 0.001)
        XCTAssertEqual(slow.words[10].start, 8.0 * 10 / 11, accuracy: 0.001)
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

    /// The captain's complaint was chords off the bar lines: every chord the fit times starts on a bar line or half bar (an even beat in 4/4),
    /// the ones in the middle of a line too.
    func testEveryTimedChordStartsOnABarLineOrHalfBar() throws {
        let t = try timeline(plan())
        let starts = t.entries.compactMap { $0.chord == nil ? nil : $0.start }
        XCTAssertEqual(starts.count, 22)
        XCTAssertEqual(starts.filter { $0 % 2 != 0 }, [])
    }

    /// A chart whose tempo is a little off the recording's still lands on the recording's bar lines: 115 BPM against the recording's 117 is
    /// within 2%, and the lines start where they do at the right tempo. A chart further off is refused unless it is within 2% of another grid's tempo: lines
    /// 8 s apart also fit 12 beats at 88 BPM, and a fit there would write each 4-bar line as 3 bars. A chart at 90 BPM is fitted there, not refused: 88 is within 2% of it, and a song with 12-beat lines at 88 reads the same.
    func testAChartTempoWithin2PercentOfTheRecordingsIsSearchedAndFurtherOffIsRefused() throws {
        let song = ChordPro.parse(Self.chart)
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrc))
        let near = try XCTUnwrap(ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 115, lyrics: lyrics))
        let t = try timeline(near)
        XCTAssertEqual(start(t, section: 0, line: 2), 32)
        XCTAssertEqual(start(t, section: 1, line: 2), 80)
        XCTAssertEqual(near.tempo, 117, accuracy: 1.5)
        for far in [110.0, 100, 80] {
            XCTAssertNil(ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: far, lyrics: lyrics), "a chart at \(far) BPM")
        }
    }

    /// Beats typed on an intro row win over the recording's, as they do on a sung line.
    func testAnIntroRowWithTypedBeatsKeepsThem() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{x_beats: 8 8}\n{end_of_verse}\n" + Self.chart
        let plan = try plan(text)
        XCTAssertFalse(plan.lines.contains { $0.section == 0 && $0.line == 0 })
        XCTAssertEqual(plan.introBars, 0)
        XCTAssertEqual(start(try timeline(plan, of: text), section: 1, line: 0), 16, "the typed 16 beats still play")
    }

    /// Beats someone typed for a line win over the recording's: the line is left as it is and the others are timed around it.
    func testALineWithTypedBeatsKeepsThem() throws {
        let typed = Self.chart.replacingOccurrences(
            of: "[D]As Thou hast been [A]Thou for[D]ever will be", with: "[D]As Thou hast been [A]Thou for[D]ever will be\n{x_beats: 8 4 4}")
        let plan = try plan(typed)
        XCTAssertFalse(plan.lines.contains { $0.section == 0 && $0.line == 3 })
        XCTAssertEqual(plan.timed, 19)
        let t = try timeline(plan, of: typed)
        XCTAssertEqual(start(t, section: 0, line: 3), 48)
        XCTAssertEqual(start(t, section: 0, line: 3, segment: 1), 56, "its own beats still play")
        XCTAssertEqual(start(t, section: 1, line: 0), 64)
    }

    /// "There is no shadow..." (17.3 s) with no chord plays as the guess for its words, and the beats before it shrink to leave the next line on beat 32.
    func testALineWithNoChordKeepsTheNextLineOnItsBarLine() throws {
        let chordless = Self.chart.replacingOccurrences(of: "There is no [A]shadow of turning with [D]Thee", with: "There is no shadow of turning with Thee")
        let t = try timeline(plan(chordless), of: chordless)
        XCTAssertEqual(start(t, section: 0, line: 2), 32)
        XCTAssertEqual(start(t, section: 0, line: 3), 48)
    }

    /// The intro rows, which have no words, are played over until the first sung chord, as the band plays them: that chord starts (8.88 s - 0.78 s
    /// into the first bar, 2.03 s a bar) 4 bars in, so the two bars of "| [D] | [G] |" are played twice, written into the play order as Intro twice.
    func testAnIntroRowIsPlayedAgainUntilTheFirstSungChord() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let plan = try plan(text)
        XCTAssertEqual(plan.introBars, 4)
        XCTAssertEqual(plan.repeats, [.init(after: 0, label: "Intro")])
        XCTAssertEqual(plan.order, ["Intro", "Intro", "Verse 1", "Chorus"])
        XCTAssertFalse(plan.lines.contains { $0.section == 0 })
        let t = try timeline(plan, of: text)
        XCTAssertEqual(t.entries.prefix(3).map(\.beats), [4, 4, 8], "the row as typed, then it again")
        XCTAssertEqual(t.played.filter { $0.chord != nil }.prefix(4).map(\.start), [0, 4, 8, 12])
        XCTAssertEqual(start(t, section: 1, line: 0), 16, "the verse's first chord, still the chart's second section")
        let order = try XCTUnwrap(plan.order)
        XCTAssertEqual(ChordPro.parse(ChordPro.settingOrder(in: text, to: order)).sections.count, 3, "the chart is drawn as written: no section was added")
    }

    /// An intro that is not a whole number of rows long, here three bars of rows in four, stretches them to fill the bars as before.
    func testAnIntroThatIsNoWholeNumberOfRowsIsStretched() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] | [A] |\n{end_of_verse}\n" + Self.chart
        let plan = try plan(text)
        XCTAssertEqual(plan.repeats, [])
        XCTAssertNil(plan.order)
        XCTAssertEqual(plan.introBars, 4)
        let t = try timeline(plan, of: text)
        XCTAssertEqual(t.entries.prefix(3).map(\.beats).reduce(0, +), 16)
        XCTAssertEqual(start(t, section: 1, line: 0), 16)
    }

    /// The recording sings the chorus a second time, 80 beats after the first: the chorus's last chord is held to that bar line, "Chorus" is written
    /// again right after it, and the song plays the chorus's 80 beats a second time.
    func testAChorusTheRecordingSingsTwiceIsPlayedAgainAndItsLastChordIsRetimed() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithTheChorusTwice))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: twice))
        XCTAssertEqual(plan.repeats, [.init(after: 1, label: "Chorus")])
        XCTAssertEqual(plan.order, ["Verse 1", "Chorus", "Chorus"])
        let t = try timeline(plan)
        let replay = try XCTUnwrap(t.entries.first { $0.replays != nil })
        XCTAssertEqual(replay.start, 144, "the second time is sung 144 beats in, as the recording has it")
        XCTAssertEqual(replay.beats, 80)
        XCTAssertEqual(start(t, section: 1, line: 0), 64)
    }

    /// The common shape: the chart writes Verse 1, Chorus, Verse 2, and the recording sings the chorus again after the second verse. The chorus is
    /// 80 beats and starts again 144 beats after its first time, on the bar line the second verse's four 16-beat lines end on: the repeat is placed
    /// after Verse 2, not after the chorus, and Verse 2's last chord is held to that bar line.
    func testAChorusSungAgainAfterAnotherSectionIsPlayedAfterThatSection() throws {
        let chart = Self.chart + "\n" + Self.verseTwo
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithVerseTwoAndTheChorusAgain))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(chart).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.repeats, [.init(after: 2, label: "Chorus")])
        XCTAssertEqual(plan.order, ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        let t = try timeline(plan, of: chart)
        let replay = try XCTUnwrap(t.entries.first { $0.replays != nil })
        XCTAssertEqual(replay.start, 208, "the chorus is sung again 208 beats in, as the recording has it")
        let last = try XCTUnwrap(t.entries.last { $0.anchor?.section == 2 && $0.replays == nil })
        XCTAssertEqual(last.start + last.beats, 208, "Verse 2's last chord is held to the second chorus's bar line")
    }

    /// PLS-776, from the review of the test above: the same chart against the whole LRCLIB answer, whose second verse is sung at the recording's own
    /// times. They drift: at 117 BPM, the tempo the recording is fitted to, Verse 2's first line at 81.99 s is (81.99 - 8.88) * 117 / 60 = 142.6 beats
    /// after the first line, a half bar before the bar line 144 that the first verse and the chorus would put it on. The chart is timed in the
    /// recording's order all the same: the first verse and the chorus on the bar lines their first words fall on, as for the chart alone (32.4, 48.4,
    /// 64.3, 72.5 and 80.8 beats in), and Verse 2 from the half bar it is sung on.
    func testASecondVerseTheRecordingSingsAHalfBarOffTheGridIsTimed() throws {
        let chart = Self.chart + "\n" + Self.verseTwo
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.fullLrc))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(chart).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.order, ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        XCTAssertEqual(plan.repeats, [.init(after: 2, label: "Chorus")])
        XCTAssertEqual(plan.timed, plan.chords, "every chord of the three sections is timed")
        let t = try timeline(plan, of: chart)
        XCTAssertEqual(start(t, section: 0, line: 2), 32)
        XCTAssertEqual(start(t, section: 0, line: 3), 48)
        XCTAssertEqual(start(t, section: 1, line: 0), 64)
        XCTAssertEqual(start(t, section: 1, line: 1), 72)
        XCTAssertEqual(start(t, section: 1, line: 2), 80)
        XCTAssertEqual(start(t, section: 2, line: 0), 142, "Verse 2, a half bar before bar line 144")
    }

    /// PLS-775, the follow-up the captain chose on the review of the play order above: a chart that writes both verses, then the chorus once, for a
    /// recording sung Verse 1, Chorus, Verse 2, Chorus, plays the sections in the recording's order and times each where it is sung, as the chart
    /// written in that order is timed: the chorus from 41.85 s (beat 64), Verse 2 from 82.71 s (beat 144) and the chorus again 208 beats in.
    func testAVerseWrittenBeforeTheChorusIsPlayedWhereTheRecordingSingsIt() throws {
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithVerseTwoAndTheChorusAgain))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(Self.versesThenChorus).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.order, ["Verse 1", "Chorus", "Verse 2", "Chorus"])
        XCTAssertEqual(plan.repeats, [.init(after: 1, label: "Chorus")], "the chorus is played again after Verse 2, the chart's second section")
        let t = try timeline(plan, of: Self.versesThenChorus)
        XCTAssertEqual(start(t, section: 2, line: 0), 64, "the chorus")
        XCTAssertEqual(start(t, section: 2, line: 4), 112, "the chorus's last line, at 66.51 s")
        XCTAssertEqual(start(t, section: 1, line: 0), 144, "Verse 2")
        XCTAssertEqual(start(t, section: 1, line: 3), 192, "Verse 2's last line, at 107.12 s")
        XCTAssertEqual(t.entries.first { $0.replays != nil }?.start, 208, "the chorus sung again")
    }

    /// An intro row with no words before those sections still opens the song, played twice up to the first sung chord.
    func testAnIntroBeforeSectionsTheRecordingReordersStillOpensTheSong() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.versesThenChorus
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithVerseTwoAndTheChorusAgain))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.order, ["Intro", "Intro", "Verse 1", "Chorus", "Verse 2", "Chorus"])
    }

    /// A chart that writes the chorus before the verse the recording sings first plays the verse first: the order is written although no section is
    /// sung twice, the verse starts the song and the chorus starts at 41.85 s, beat 64.
    func testAChorusWrittenBeforeTheVerseSungFirstIsPlayedAfterIt() throws {
        let plan = try plan(Self.chorusFirst)
        XCTAssertEqual(plan.order, ["Verse 1", "Chorus"])
        XCTAssertEqual(plan.repeats, [])
        let t = try timeline(plan, of: Self.chorusFirst)
        XCTAssertEqual(start(t, section: 1, line: 0), 0, "Verse 1")
        XCTAssertEqual(start(t, section: 0, line: 0), 64, "the chorus")
    }

    /// A chart that writes the hymn's three verses before the chorus, for the recording that sings Verse 1, Chorus, Verse 2, Chorus and skips the
    /// third verse: the recording cannot say where Verse 3 goes, so the chart keeps the order it writes, with no order written, rather than
    /// playing that verse between Verse 1 and the chorus.
    func testASectionTheRecordingNeverSingsLeavesTheOrderAsWritten() throws {
        let verseThree = """
            {start_of_verse: Verse 3}
            [D]Summer and winter and [G]springtime and [D]harvest
            [D]Sun, moon and [A]stars in their courses a[D]bove
            [D]Join with all nature in [G]manifold [A]witness
            [G]To Thy great faithfulness, [D]mercy and [A]love
            {end_of_verse}
            """
        let text = Self.versesThenChorus.replacingOccurrences(of: "{start_of_chorus: Chorus}", with: verseThree + "\n{start_of_chorus: Chorus}")
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithVerseTwoAndTheChorusAgain))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertNil(plan.order)
    }

    /// The reordered chart, after a line of Verse 2 and one of the chorus lose their beats (a chord changed), is timed again in the order it now has:
    /// the order stays, and the two lines come back where the recording sings them, 58.44 s (beat 96) and 90.85 s (beat 160).
    func testTimingAgainOnAReorderedChartKeepsItsOrder() throws {
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithVerseTwoAndTheChorusAgain))
        let first = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(Self.versesThenChorus).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        var kept = first
        kept.lines.removeAll { ($0.section, $0.line) == (1, 1) || ($0.section, $0.line) == (2, 3) }
        let text = written(kept, of: Self.versesThenChorus)
        let song = ChordPro.parse(text)
        let again = try XCTUnwrap(ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics, order: song.order))
        XCTAssertNil(again.order, "the chart keeps the order it has")
        let t = try timeline(again, of: text)
        XCTAssertEqual(start(t, section: 2, line: 3), 96, "the chorus's fourth line")
        XCTAssertEqual(start(t, section: 1, line: 1), 160, "Verse 2's second line")
        XCTAssertEqual(t.entries.first { $0.replays != nil }?.start, 208)
    }

    /// PLS-777: a chart timed with a section the recording sings again, after a chord edit takes the beats off the lines before the replay
    /// (`ChartEditSession.beatsNoLongerFit`), is timed again in the order it has, and those lines come back as the first timing wrote them: the last
    /// chord is held up to where the recording sings the section again, so the replay starts there. The chorus sung twice at the end starts again
    /// 144 beats in; sung again after Verse 2, 208 beats in; sung twice before a verse at 122.78 s, 144 beats in, and the verse follows its 80 beats at 224.
    /// Each edit leaves three chords or more to time, the fewest a plan is made from.
    func testTimingAgainHoldsTheChordBeforeASectionTheOrderPlaysAgain() throws {
        let verseAfter = Self.chart + "\n{start_of_verse: Verse 2}\n[D]Pardon for sin and a [A]peace that en[D]dureth\n{end_of_verse}\n"
        let cases: [(chart: String, lrc: String, section: Int, lines: [Int], replay: Int, verse: (section: Int, start: Int)?)] = [
            (Self.chart, Self.lrcWithTheChorusTwice, 1, [4], 144, nil),
            (Self.chart + "\n" + Self.verseTwo, Self.lrcWithVerseTwoAndTheChorusAgain, 2, [2, 3], 208, nil),
            (verseAfter, Self.lrcWithTheChorusTwice + "\n[02:02.78]Pardon for sin and a peace that endureth", 1, [4], 144, (2, 224)),
        ]
        for c in cases {
            let lyrics = try XCTUnwrap(TimedLyrics(lrc: c.lrc))
            let first = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(c.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
            let timed = first.lines.filter { $0.section == c.section && c.lines.contains($0.line) }
            XCTAssertEqual(timed.count, c.lines.count)
            let edited = c.lines.reduce(written(first, of: c.chart)) { ChordPro.settingBeats(in: $0, section: c.section, line: $1, to: nil) }
            let song = ChordPro.parse(edited)
            let again = try XCTUnwrap(
                ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics, order: song.order), "replay at \(c.replay)")
            XCTAssertNil(again.order, "the chart keeps the order it has")
            XCTAssertEqual(again.lines, timed, "the edited lines are timed as the first timing timed them, replay at \(c.replay)")
            let t = try timeline(again, of: edited)
            XCTAssertEqual(t.entries.first { $0.replays != nil }?.start, c.replay, "where the recording sings the section again")
            if let verse = c.verse { XCTAssertEqual(start(t, section: verse.section, line: 0), verse.start, "the verse after the replay") }
        }
    }

    /// A chart that says the chorus again itself, or holds two sections with the same words, is the band's order already: nothing is added.
    func testAChartThatAlreadySaysTheOrderGetsNoRepeat() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithTheChorusTwice))
        let said = ChordPro.parse(Self.chart + "\n{chorus: Chorus}\n").sections
        XCTAssertEqual(ChordTiming.plan(sections: said, beatsPerBar: 4, tempo: 118, lyrics: twice)?.repeats ?? [], [])
        let twin = ChordPro.parse(
            Self.chart + "\n{start_of_chorus: Chorus 2}\n"
                + Self.chart.components(separatedBy: "{start_of_chorus: Chorus}")[1].components(separatedBy: "{end_of_chorus}")[0] + "{end_of_chorus}\n"
        ).sections
        XCTAssertEqual(ChordTiming.plan(sections: twin, beatsPerBar: 4, tempo: 118, lyrics: twice)?.repeats ?? [], [])
        XCTAssertNil(
            ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: twice, order: ["Verse 1", "Chorus"])?.order,
            "a play order the chart already has is not written over")
    }

    /// PLS-779: a saved order the chart no longer fits plays nothing, so it counts as none and the recording's order is planned in its place: an intro
    /// row added after the order `Verse 1; Chorus` was written, which that order leaves out, is played twice again, and a chorus-first chart whose order
    /// still names a bridge that was taken out gets the verse played first.
    func testAPlayOrderTheChartNoLongerFitsIsPlannedAsNone() throws {
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrc))
        let intro = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        for (text, saved, order) in [
            (intro, ["Verse 1", "Chorus"], ["Intro", "Intro", "Verse 1", "Chorus"]),
            (Self.chorusFirst, ["Verse 1", "Bridge", "Chorus"], ["Verse 1", "Chorus"]),
        ] {
            let sections = ChordPro.parse(text).sections
            let plan = try XCTUnwrap(ChordTiming.plan(sections: sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics, order: saved))
            XCTAssertEqual(plan.order, order, "saved order \(saved)")
            XCTAssertEqual(
                plan, ChordTiming.plan(sections: sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics), "planned as for a chart with no order: \(saved)")
        }
    }

    /// A section whose label has a count, one two sections share, or one holding the ";" a play order splits names on, cannot be named in a play order: the recording's chorus stays a section sung
    /// twice that the chart does not say, and the intro stretches as it did before.
    func testASectionThatCannotBeNamedGetsNoRepeat() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithTheChorusTwice))
        for rename in ["Chorus (2x)", "Verse 1", "Chorus; Part A"] {
            let text = Self.chart.replacingOccurrences(of: "{start_of_chorus: Chorus}", with: "{start_of_chorus: \(rename)}")
            XCTAssertEqual(
                try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: twice)).repeats, [], rename)
        }
        let counted = "{start_of_verse: Intro (2x)}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let plan = try plan(counted)
        XCTAssertEqual(plan.repeats, [])
        XCTAssertNil(plan.order)
        XCTAssertEqual(plan.introBars, 4, "the intro row is stretched to the bars before the first sung chord")
    }

    /// A second verse that changes a few words of the first is a section of its own, not the first one sung again: each is timed from its own words,
    /// and nothing is added to the play order.
    func testAVerseThatOnlyChangesAFewWordsIsNotTheFirstVerseAgain() throws {
        let one = "Great is Thy faithfulness O God my Father there is no shadow of turning"
        let two = "Great is Thy faithfulness O God my Father there is no shadow of changing"
        let chart = """
            {tempo: 118}
            {start_of_verse: Verse 1}
            [D]\(one) with [G]Thee
            {end_of_verse}
            {start_of_verse: Verse 2}
            [D]\(two) with [G]Thee
            {end_of_verse}
            {start_of_verse: Verse 3}
            [D]Morning by morning new mercies I see all I have needed Thy hand hath [A]provided
            {end_of_verse}
            """
        let lyrics = try XCTUnwrap(
            TimedLyrics(
                lrc:
                    "[00:08.88]\(one) with Thee\n[00:25.15]\(two) with Thee\n[00:41.42]Morning by morning new mercies I see all I have needed Thy hand hath provided"
            ))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(chart).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.repeats, [])
        XCTAssertNil(plan.order)
        XCTAssertTrue(plan.lines.contains { $0.section == 1 }, "Verse 2's chords are timed from its own words")
        let wordsOf = ChordTiming.chartWords(of: ChordPro.parse(chart).sections, beatsPerBar: 4)
        XCTAssertEqual(
            ChordTiming.laterPasses(sections: ChordPro.parse(chart).sections, wordRanges: wordsOf.ranges, chart: wordsOf.words, sung: lyrics.words), [],
            "no section is read as another sung again")
    }

    /// The chart's verse after the chorus is sung at `pardon` seconds, after the chorus twice.
    private func planWithAVerseAfterTheChorus(pardon: String) throws -> ChordTiming.Plan? {
        let text = Self.chart + "\n{start_of_verse: Verse 2}\n[D]Pardon for sin and a [A]peace that en[D]dureth\n{end_of_verse}\n"
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.lrcWithTheChorusTwice + "\n[\(pardon)]Pardon for sin and a peace that endureth"))
        return ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics)
    }

    /// The repeat stands after the chorus when the verse that follows it is sung where the second time ends: 144 + 80 = 224 beats in is 122.8 s.
    func testARepeatEndingWhereTheNextSectionIsSungIsWritten() throws {
        XCTAssertEqual(try planWithAVerseAfterTheChorus(pardon: "02:02.78")?.repeats, [.init(after: 1, label: "Chorus")])
    }

    /// The second time of the chorus is left out when the verse after it comes 96 beats after the second time starts instead of the chorus's 80:
    /// the band holds or adds something the chart cannot say, and the chords keep the beats they get without a repeat.
    func testARepeatThatDoesNotLeadToWhatFollowsIsNotWritten() throws {
        let plan = try XCTUnwrap(planWithAVerseAfterTheChorus(pardon: "02:10.92"))
        XCTAssertEqual(plan.repeats, [])
        XCTAssertNil(plan.order)
    }

    /// A word alone is as likely a coincidence: only words in a run of three that match in both texts give a second.
    func testOnlyARunOfMatchingWordsIsTrusted() {
        func sung(_ words: [String]) -> [TimedLyrics.Word] { words.enumerated().map { TimedLyrics.Word(text: $1, start: Double($0)) } }
        let chart = ["great", "is", "thy", "faithfulness", "o", "god"]
        XCTAssertEqual(ChordTiming.trustedSeconds(chart: chart, sung: sung(["great", "day", "thy", "kingdom", "o", "lord"])), [:], "words apart")
        XCTAssertEqual(ChordTiming.trustedSeconds(chart: chart, sung: sung(["x", "great", "is", "thy", "y"])), [0: 1, 1: 2, 2: 3], "a run of three")
    }

    func testAChartThatTheRecordingDoesNotMatchIsLeftAlone() throws {
        let other = try XCTUnwrap(
            TimedLyrics(lrc: "[00:01.00]Completely different words here\n[00:12.00]Nothing the chart says at all\n[00:20.00]More of them"))
        XCTAssertNil(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: other))
        XCTAssertNil(
            ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 0, lyrics: try XCTUnwrap(TimedLyrics(lrc: Self.lrc))))
    }

    /// Lyrics that stop after the chorus's third line time the chords up to there and leave the lines they never reach as they were.
    func testLinesTheRecordingNeverReachesAreNotChanged() throws {
        let verseOnly = try XCTUnwrap(TimedLyrics(lrc: Self.lrc.split(separator: "\n").prefix(7).joined(separator: "\n")))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(Self.chart).sections, beatsPerBar: 4, tempo: 118, lyrics: verseOnly))
        XCTAssertEqual(plan.lines.filter { $0.section == 1 && $0.line >= 3 }, [])
        XCTAssertTrue(plan.lines.contains { $0.section == 1 && $0.line == 2 })
        XCTAssertLessThan(plan.timed, plan.chords)
    }

    /// The play order stands after the header directives and replaces an order already there; the rest of the text, its line ends included,
    /// stays as it was, and a rewritten or transposed copy keeps the order.
    func testThePlayOrderIsWrittenAfterTheHeaderAndReplacedWhenThereIsOne() {
        let text = "{title: One}\r\n{key: D}\r\n[D]one\r\n"
        let written = ChordPro.settingOrder(in: text, to: ["A", "B", "A"])
        XCTAssertEqual(written, "{title: One}\r\n{key: D}\r\n{x_order: A; B; A}\r\n[D]one\r\n")
        XCTAssertEqual(ChordPro.parse(written).order, ["A", "B", "A"])
        XCTAssertEqual(ChordPro.settingOrder(in: written, to: ["B"]), "{title: One}\r\n{key: D}\r\n{x_order: B}\r\n[D]one\r\n")
        XCTAssertEqual(ChordPro.parse(ChordPro.write(ChordPro.parse(written))).order, ["A", "B", "A"], "a transposed or rewritten copy keeps the order")
        XCTAssertEqual(ChordPro.settingOrder(in: "[D]one", to: ["A"]), "{x_order: A}\n[D]one")
    }

    /// Taking the order away (PLS-779) removes its line with that line's end, or the end before it when it is the text's last line, and leaves the
    /// rest as it was; every order line goes, since the last one is the one read.
    func testThePlayOrderIsTakenAwayWithItsLine() {
        XCTAssertEqual(ChordPro.settingOrder(in: "{title: One}\r\n{x_order: A; B}\r\n[D]one\r\n", to: nil), "{title: One}\r\n[D]one\r\n")
        XCTAssertEqual(ChordPro.settingOrder(in: "[D]one\n{x_order: A}", to: nil), "[D]one")
        XCTAssertEqual(ChordPro.settingOrder(in: "{x_order: A}", to: nil), "")
        XCTAssertEqual(ChordPro.settingOrder(in: "{x_order: A}\n[D]one\n{x_order: B}\n", to: nil), "[D]one\n")
        XCTAssertEqual(ChordPro.settingOrder(in: "{title: One}\n[D]one", to: nil), "{title: One}\n[D]one")
    }

    /// A new order written over a text holding two order lines leaves one, the new one, in the first one's place: the parser reads the last
    /// order line, so a later one left behind would keep the old order in force.
    func testANewPlayOrderReplacesEveryOrderLine() {
        let text = "{title: T}\n{x_order: Verse 1; Chorus}\n{start_of_verse: Verse 1}\nG\n{end_of_verse}\n{x_order: Verse 1; Bridge; Chorus}\n"
        let written = ChordPro.settingOrder(in: text, to: ["Verse 1", "Verse 1"])
        XCTAssertEqual(written, "{title: T}\n{x_order: Verse 1; Verse 1}\n{start_of_verse: Verse 1}\nG\n{end_of_verse}\n")
        XCTAssertEqual(ChordPro.parse(written).order, ["Verse 1", "Verse 1"])
    }

    /// The timeline plays the order, for the click and the band: a section the order names again plays as a repeat, and an order that no longer fits the chart (a name that is no
    /// section's, a section it leaves out) leaves the chart as it is.
    func testAPlayOrderThatNoLongerFitsTheChartIsIgnored() {
        let sections = ChordPro.parse("{start_of_verse: Verse 1}\n[D]one\n{end_of_verse}\n{start_of_chorus: Chorus}\n[G]two\n{end_of_chorus}\n").sections
        XCTAssertEqual(sections.playing(in: ["Verse 1", "Chorus", "Verse 1"]).map(\.repeatOf), [nil, nil, "Verse 1"])
        XCTAssertEqual(sections.playing(in: ["Verse 1"]), sections, "leaves out the chorus")
        XCTAssertEqual(sections.playing(in: ["Verse 1", "Chorus", "Bridge"]), sections, "names a section the chart has not")
        XCTAssertEqual(sections.playing(in: nil), sections)
    }

    /// The first sung line is moved half a bar (2 beats) later than a whole number of intro rows: the third line still starts where the
    /// recording has it (16 beats of intro and two 16-beat lines in), because the first sung chord is held the 2 beats more.
    func testAnIntroHalfABarOffARowGivesTheDifferenceToTheFirstSungChord() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let base = try plan(text)
        var lines = Self.lrc.split(separator: "\n").map(String.init)
        lines[0] = "[00:09.90]" + lines[0].dropFirst(10)
        let moved = try XCTUnwrap(
            ChordTiming.plan(
                sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: lines.joined(separator: "\n")))))
        XCTAssertEqual(moved.repeats, [.init(after: 0, label: "Intro")])
        let (before, after) = (try timeline(base, of: text), try timeline(moved, of: text))
        XCTAssertEqual(start(before, section: 1, line: 2), 48, "the third line, as the recording has it")
        XCTAssertEqual(start(after, section: 1, line: 2), 48, "starts where it did, not 2 beats early")
        XCTAssertEqual(start(after, section: 1, line: 0), 16, "the first chord is the bar line before it, as the rows end")
    }

    /// The intro is played twice and the first sung line is half a bar late (the test above); that line and the third lose their beats and the chart is
    /// timed again. The click still starts the chord at beat 16, so it takes the 2 beats as the first timing gave it, not the recording's plain gap.
    func testTimingAgainAfterAHalfBarIntroKeepsTheFirstSungChordsDifference() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        var lines = Self.lrc.split(separator: "\n").map(String.init)
        lines[0] = "[00:09.90]" + lines[0].dropFirst(10)
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: lines.joined(separator: "\n")))
        let first = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        var written = ChordPro.settingOrder(
            in: first.lines.reduce(text) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }, to: try XCTUnwrap(first.order))
        // The first line and the third lose their beats, so the second line's typed beats lie between the chords the recording times again.
        for line in [0, 2] {
            let target = try XCTUnwrap(first.lines.first { $0.section == 1 && $0.line == line })
            written = written.replacingOccurrences(of: "{x_beats: " + target.beats.map(String.init).joined(separator: " ") + "}", with: "")
        }
        let song = ChordPro.parse(written)
        let again = try XCTUnwrap(ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics, order: song.order))
        let t = try timeline(again, of: written)
        XCTAssertEqual(start(t, section: 1, line: 0), 16)
        XCTAssertEqual(start(t, section: 1, line: 2), 48, "the third line is where the recording has it, not 2 beats early")
    }

    /// A chart with the intro played twice, after a few of its lines lose their beats (a chord changed), is timed again as the order plays it:
    /// the intro row is left alone and the lines come back where they were, not two rows late.
    func testTimingAgainOnAChartWithAnIntroOrderLeavesTheIntroAlone() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let first = try plan(text)
        var written = ChordPro.settingOrder(
            in: first.lines.reduce(text) { ChordPro.settingBeats(in: $0, section: $1.section, line: $1.line, to: $1.beats) }, to: try XCTUnwrap(first.order))
        let target = try XCTUnwrap(first.lines.first { $0.section == 1 && $0.line == 2 })
        written = written.replacingOccurrences(of: "{x_beats: " + target.beats.map(String.init).joined(separator: " ") + "}", with: "")
        let song = ChordPro.parse(written)
        let again = try XCTUnwrap(
            ChordTiming.plan(sections: song.sections, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: Self.lrc)), order: song.order))
        XCTAssertNil(again.order, "the chart keeps the order it has")
        XCTAssertFalse(again.lines.contains { $0.section == 0 }, "the intro row is not stretched over its two passes")
        XCTAssertTrue(again.lines.contains { $0.section == 1 && $0.line == 2 })
        let t = try timeline(again, of: written)
        XCTAssertEqual(start(t, section: 1, line: 0), 16)
        XCTAssertEqual(start(t, section: 1, line: 2), 48)
    }

    /// The first sung chord falls a pickup 2 beats before the end of the second intro row, and the next chord is 2 beats on: the 2 beats the rows
    /// are short would leave it no beat, so the rows are stretched to the bars before it instead of played twice.
    func testAnIntroThatWouldLeaveTheFirstSungChordNoBeatIsStretched() throws {
        let text =
            "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n"
            + Self.chart.replacingOccurrences(
                of: "[D]Great is Thy faith[G]fulness, O God my [D]Father", with: "[D]Great is [G]Thy faithfulness, O God my [D]Father")
        var lines = Self.lrc.split(separator: "\n").map(String.init)
        lines[0] = "[00:07.86]" + lines[0].dropFirst(10)
        let lyrics = try XCTUnwrap(TimedLyrics(lrc: lines.joined(separator: "\n")))
        let plan = try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        XCTAssertEqual(plan.repeats, [])
        XCTAssertNil(plan.order)
        XCTAssertEqual(
            try timeline(plan, of: text).entries.prefix(2).map(\.beats).reduce(0, +), 14,
            "the rows fill the 14 beats before the first chord, not 8 beats played twice")
    }

    /// The whole recording against a chart that has the verse and the chorus only: it sings the chorus again at 1:54, 95 beats after the chart's chorus
    /// ends its last line, which no chord can be held for, so no second chorus is written; the intro row is still played twice.
    func testASecondChorusTooFarFromTheChartsChorusIsNotWritten() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        let plan = try XCTUnwrap(
            ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: try XCTUnwrap(TimedLyrics(lrc: Self.fullLrc))))
        XCTAssertEqual(plan.repeats, [.init(after: 0, label: "Intro")])
    }

    /// The bars before the first sung chord are counted in half bars, so a recording that opens late gives 16, 20 or 24 beats of intro: two times the 8
    /// beats of "| [D] | [G] |", then neither two nor three, then three. Whole rows are played again, and 20 beats are stretched to fill as before.
    func testTheIntroIsPlayedAgainOnlyWhenItIsAWholeNumberOfRowsLong() throws {
        let text = "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n" + Self.chart
        func plan(delayedBy beats: Double) throws -> ChordTiming.Plan {
            let lyrics = try XCTUnwrap(TimedLyrics(lrc: Self.shifted(Self.lrc, by: beats * 60 / 118)))
            return try XCTUnwrap(ChordTiming.plan(sections: ChordPro.parse(text).sections, beatsPerBar: 4, tempo: 118, lyrics: lyrics))
        }
        XCTAssertEqual(try plan(delayedBy: 2).repeats, [.init(after: 0, label: "Intro")], "16 beats: two rows")
        XCTAssertEqual(try plan(delayedBy: 7).repeats, [.init(after: 0, label: "Intro", count: 2)], "24 beats: three rows")
        let stretched = try plan(delayedBy: 4)
        XCTAssertEqual(stretched.repeats, [], "20 beats: between two rows and three")
        XCTAssertTrue(stretched.lines.contains { $0.section == 0 })
    }
}
