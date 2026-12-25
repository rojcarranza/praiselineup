import XCTest

@testable import ChordKit
@testable import Domain
@testable import PraiseLineup

/// What a phone works out for a song by itself from a recording's timed lyrics (PLS-706 part 2, PLS-767 parts 2 and 3): the beats and play order
/// the fit kept, as a chart reads them, and nothing written into the team's chart text.
final class ChordFitTests: XCTestCase {
    private var song: Song {
        Song(id: "faithful", title: "Great Is Thy Faithfulness", artist: "Traditional", key: "D", time: "4/4", bpm: 118, chordPro: ChordTimingTests.chart)
    }
    private var lyrics: TimedLyrics { TimedLyrics(lrc: ChordTimingTests.lrc)! }

    private func fit(_ chordPro: String, bpm: Int = 118, lyrics: TimedLyrics? = nil, tempo: Double? = nil) -> ChordTimingMachine.Outcome {
        ChordFit.outcome(chordPro: chordPro, beatsPerBar: 4, chartTempo: bpm, lyrics: lyrics ?? self.lyrics, recordingTempo: tempo)
    }

    private struct NotTimed: Error {}

    private func timing(_ outcome: ChordTimingMachine.Outcome, file: StaticString = #filePath, line: UInt = #line) throws -> ChordTimingMachine.Timing {
        guard case .timed(let timing) = outcome else {
            XCTFail("expected a timing, got \(outcome)", file: file, line: line)
            throw NotTimed()
        }
        return timing
    }

    func testAChartIsTimedFromTheRecordingsWordsAndTheChartTextItselfIsNotChanged() throws {
        let chart = song.chordPro
        let timing = try timing(fit(chart))
        XCTAssertGreaterThanOrEqual(timing.timedChords, 3)
        XCTAssertEqual(timing.chords, 22)
        XCTAssertFalse(chart.contains("{x_beats:"))
        XCTAssertTrue(timing.apply(to: chart).contains("{x_beats:"), "applied, the chart holds the beats")
        XCTAssertEqual(song.chordPro, chart, "timing is read from the chart, never written into the song")
    }

    /// PLS-767 part 2: a chart written at 104 for a recording at 118 is timed as one written at the recording's pace.
    func testAChartNearTheRecordingsTempoIsTimedAtTheRecordingsTempo() throws {
        let expected = fit(song.chordPro, bpm: 118)
        XCTAssertNotEqual(fit(song.chordPro, bpm: 104), expected, "at the chart's own 104 the plan differs")
        XCTAssertEqual(fit(song.chordPro, bpm: 104, tempo: 117.8), expected)
    }

    /// The captain's far_tempo answer: a chart more than a quarter from the recording is not timed, and both tempos are named.
    func testAChartFarFromTheRecordingsTempoIsNotTimedAndSaysBothTempos() {
        XCTAssertEqual(fit(song.chordPro, bpm: 150, tempo: 117.8), .notTimed(.farTempo(chart: 150, recording: 118)))
        XCTAssertEqual(
            ChordTimingMachine.farTempoMessage(chart: 150, recording: 118),
            "This chart says 150 BPM, but the recording plays at about 118 BPM, so the chord light stays off. Check the song's tempo.")
    }

    func testRecordingWordsThatDoNotMatchLeaveTheChartAsItIs() throws {
        let other = try XCTUnwrap(TimedLyrics(lrc: "[00:01.00]Completely different words here\n[00:12.00]Nothing the chart says at all"))
        XCTAssertEqual(fit(song.chordPro, lyrics: other), .notTimed(.noMatch))
    }

    /// A chart whose chords all have beats (typed, or timed before) says so instead of blaming the recording: beats typed in the chart win.
    func testAChartWhoseBeatsAreTypedIsLeftAsItIs() throws {
        let typed = try timing(fit(song.chordPro)).apply(to: song.chordPro)
        XCTAssertEqual(fit(typed), .notTimed(.alreadyTimed))
    }

    func testARepeatedChorusIsKeptAsTheRecordingsPlayOrderAndTheChartIsDrawnAsWritten() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithTheChorusTwice))
        let timing = try timing(fit(song.chordPro, lyrics: twice))
        XCTAssertEqual(timing.order, ["Verse 1", "Chorus", "Chorus"])
        let applied = ChordPro.parse(timing.apply(to: song.chordPro))
        XCTAssertEqual(applied.order, ["Verse 1", "Chorus", "Chorus"])
        XCTAssertEqual(applied.sections.count, 2, "the chart is drawn as it was")
    }

    /// PLS-777: a chord added before the repeat takes its line's beats away; timing again keeps the chart's order and plays the chorus again 144 beats in.
    func testAChordAddedBeforeTheRepeatIsTimedSoTheRepeatStaysWhereTheRecordingSingsIt() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithTheChorusTwice))
        var saved = song
        saved.chordPro = try timing(fit(song.chordPro, lyrics: twice)).apply(to: song.chordPro)
        var session = ChartEditSession(song: saved, marks: [], scope: .all, mayChangeTeam: true)
        XCTAssertTrue(session.addChord("Bm", at: ChartWordTarget(anchor: InkAnchor(section: 1, line: 4, segment: 1), offset: 27, text: "Lord, ")))
        XCTAssertNil(session.song.chart.sections[1].lines[4].beats, "the chord edit took the line's beats")
        let again = try timing(fit(session.song.chordPro, lyrics: twice))
        XCTAssertFalse(again.setsOrder, "the chart already says the order")
        let chart = ChordPro.parse(again.apply(to: session.song.chordPro))
        XCTAssertEqual(chart.order, ["Verse 1", "Chorus", "Chorus"])
        let timeline = try XCTUnwrap(ChordTimeline(sections: chart.sections.anchoredToChart.playing(in: chart.order), beatsPerBar: 4))
        XCTAssertEqual(timeline.entries.first { $0.replays != nil }?.start, 144)
    }

    /// PLS-779: a saved order that leaves out the intro row added after it was written plays nothing; the recording's order takes its place and the
    /// chart reads as the one with no order line.
    func testAPlayOrderTheChartNoLongerFitsIsReplacedByTheRecordings() throws {
        let intro = ChordTimingTests.chart.replacingOccurrences(
            of: "{start_of_verse: Verse 1}", with: "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n{start_of_verse: Verse 1}")
        let saved = intro.replacingOccurrences(of: "{time: 4/4}\n", with: "{time: 4/4}\n{x_order: Verse 1; Chorus}\n")
        let timing = try timing(fit(saved))
        XCTAssertTrue(timing.setsOrder)
        XCTAssertEqual(ChordPro.parse(timing.apply(to: saved)).order, ["Intro", "Intro", "Verse 1", "Chorus"])
        XCTAssertEqual(timing.apply(to: saved), try self.timing(fit(intro)).apply(to: intro), "timed and ordered as the chart with no order line")
    }

    /// The saved order names a bridge taken out of the chart and the recording sings the chart as written: the line that plays nothing goes.
    func testAPlayOrderTheChartNoLongerFitsGoesWhenTheRecordingSingsTheChartAsWritten() throws {
        let saved = ChordTimingTests.chart.replacingOccurrences(of: "{time: 4/4}\n", with: "{time: 4/4}\n{x_order: Verse 1; Bridge; Chorus}\n")
        let timing = try timing(fit(saved))
        XCTAssertTrue(timing.setsOrder)
        XCTAssertNil(timing.order)
        let applied = timing.apply(to: saved)
        XCTAssertFalse(applied.contains("{x_order"), "the line that plays nothing is still in the chart")
        XCTAssertEqual(applied, try self.timing(fit(ChordTimingTests.chart)).apply(to: ChordTimingTests.chart))
    }

    /// PLS-775: a chart that writes the chorus before the verse the recording sings first gets the recording's order and is drawn as written.
    func testAChartSungInAnotherOrderGetsThatOrder() throws {
        let timing = try timing(fit(ChordTimingTests.chorusFirst))
        XCTAssertEqual(timing.order, ["Verse 1", "Chorus"])
        let applied = ChordPro.parse(timing.apply(to: ChordTimingTests.chorusFirst))
        XCTAssertEqual(applied.sections.map(\.label), ["Chorus", "Verse 1"], "the chart is drawn as it is written")
    }
}
