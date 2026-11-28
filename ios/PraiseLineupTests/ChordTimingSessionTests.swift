import XCTest
@testable import PraiseLineup

/// Timing the team's chart from a recording (PLS-706 part 2, the captain's words: "saving to the team chart only from a device allowed to
/// change it"): Edit chart sets the draft's beats from the recording's timed lyrics only for a person who may change the team's chart, on its For
/// everyone side, and the button's state moves only through `ChordTimingRun.handle`.
final class ChordTimingSessionTests: XCTestCase {
    private var song: Song { Song(id: "faithful", title: "Great Is Thy Faithfulness", artist: "Traditional", key: "D", time: "4/4", bpm: 118, chordPro: ChordTimingTests.chart) }
    private var lyrics: TimedLyrics { TimedLyrics(lrc: ChordTimingTests.lrc)! }

    func testALeaderTimesTheDraftAndUndoTakesItBack() {
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        let result = session.timeChords(from: lyrics)
        guard case .timed(let timed, let chords, let repeats, _) = result else { return XCTFail("expected timed, got \(result)") }
        XCTAssertGreaterThanOrEqual(timed, 3)
        XCTAssertEqual(chords, 22)
        XCTAssertEqual(repeats, 0)
        XCTAssertTrue(session.songChanged)
        XCTAssertTrue(session.song.chordPro.contains("{x_beats:"))
        XCTAssertEqual(session.changeCount, 1, "one step")
        session.undo()
        XCTAssertEqual(session.song.chordPro, song.chordPro)
    }

    /// Part 2 of PLS-767: a chart written at 104 for a recording at 118 is timed as one written at the recording's pace.
    func testAChartNearTheRecordingsTempoIsTimedAtTheRecordingsTempo() {
        var slow = song
        slow.bpm = 104
        var session = ChartEditSession(song: slow, marks: [], scope: .all, mayChangeTeam: true)
        var reference = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        var chartPace = ChartEditSession(song: slow, marks: [], scope: .all, mayChangeTeam: true)
        let expected = reference.timeChords(from: lyrics)
        XCTAssertNotEqual(chartPace.timeChords(from: lyrics), expected, "at the chart's own 104 the plan differs")
        XCTAssertEqual(session.timeChords(from: lyrics, recordingTempo: 117.8), expected)
        XCTAssertEqual(session.song.chordPro, reference.song.chordPro)
    }

    func testAChartFarFromTheRecordingsTempoIsNotTimedAndSaysBothTempos() {
        var fast = song
        fast.bpm = 150
        var session = ChartEditSession(song: fast, marks: [], scope: .all, mayChangeTeam: true)
        XCTAssertEqual(session.timeChords(from: lyrics, recordingTempo: 117.8), .farTempo(chart: 150, recording: 118))
        XCTAssertFalse(session.hasChanges)
        XCTAssertEqual(ChordTimingRun.farTempoMessage(chart: 150, recording: 118),
                       "This chart says 150 BPM, but the recording plays at about 118 BPM, so the chord light stays off. Check the song's tempo.")
    }

    func testAPersonWhoMayNotChangeTheTeamsChartChangesNothing() {
        var member = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: false)
        XCTAssertEqual(member.timeChords(from: lyrics), .refused)
        XCTAssertFalse(member.hasChanges)
        XCTAssertEqual(member.song.chordPro, song.chordPro)
        XCTAssertFalse(member.allows(.timeChords))
    }

    func testJustForMeIsNotTheTeamsChart() {
        var leader = ChartEditSession(song: song, marks: [], scope: .me, mayChangeTeam: true)
        XCTAssertEqual(leader.timeChords(from: lyrics), .refused)
        XCTAssertFalse(leader.hasChanges)
    }

    func testRecordingWordsThatDoNotMatchLeaveTheChartAsItIs() throws {
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        let other = try XCTUnwrap(TimedLyrics(lrc: "[00:01.00]Completely different words here\n[00:12.00]Nothing the chart says at all"))
        XCTAssertEqual(session.timeChords(from: other), .noMatch)
        XCTAssertFalse(session.hasChanges)
    }

    /// A leader presses Time again on a chart this timing saved: the answer says every chord has beats, not that the recording does not match.
    func testAChartAlreadyTimedSaysSoInsteadOfNoMatch() throws {
        var first = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        guard case .timed = first.timeChords(from: lyrics) else { return XCTFail("the chart was not timed") }
        var saved = song
        saved.chordPro = first.song.chordPro
        var again = ChartEditSession(song: saved, marks: [], scope: .all, mayChangeTeam: true)
        XCTAssertEqual(again.timeChords(from: lyrics), .alreadyTimed)
        XCTAssertFalse(again.hasChanges)
    }

    func testARunMovesOnlyThroughItsEventsAndALateAnswerIsDropped() {
        var run = ChordTimingRun()
        XCTAssertEqual(run.handle(.start), .fetch(start: 1))
        XCTAssertNil(run.handle(.start), "one fetch at a time")
        run.handle(.dismiss)
        XCTAssertEqual(run.state, .idle)
        run.handle(.timed(start: 1, chords: 9, of: 9, repeats: 0, ordered: false))
        XCTAssertEqual(run.state, .idle, "the answer of a start that was dismissed changes nothing")
        XCTAssertEqual(run.handle(.start), .fetch(start: 3))
        XCTAssertNil(run.handle(.answered(start: 1)), "nor are the lyrics of a start that was dismissed")
        run.handle(.timed(start: 1, chords: 9, of: 9, repeats: 0, ordered: false))
        XCTAssertEqual(run.state, .fetching, "nor does the answer of an older start")
        run.handle(.failed(start: 3, .noTimedLyrics))
        XCTAssertEqual(run.state, .problem(.noTimedLyrics))
        XCTAssertNotNil(run.message)
        XCTAssertEqual(run.handle(.start), .fetch(start: 4))
        XCTAssertNil(run.handle(.answered(start: 3)), "the lyrics of an older start are not fitted")
        XCTAssertEqual(run.handle(.answered(start: 4)), .fit)
        run.handle(.timed(start: 4, chords: 7, of: 12, repeats: 1, ordered: true))
        XCTAssertEqual(run.state, .timed(chords: 7, of: 12, repeats: 1, ordered: true))
        XCTAssertEqual(run.message, "Timed 7 of 12 chords from the recording and added its play order (repeats: 1). Check them, then Save.")
    }

    /// The recording sings the chorus twice: the leader's Time chords writes the play order into the chart as one step, and Undo takes it back with the beats.
    func testARepeatedChorusIsWrittenIntoTheDraftAsOneStepUndoTakesBack() throws {
        var session = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        let twice = try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithTheChorusTwice))
        guard case .timed(_, _, let repeats, _) = session.timeChords(from: twice) else { return XCTFail("the chart was not timed") }
        XCTAssertEqual(repeats, 1)
        XCTAssertEqual(session.song.chart.order, ["Verse 1", "Chorus", "Chorus"])
        XCTAssertEqual(session.song.chart.sections.count, 2, "the chart is drawn as it was")
        XCTAssertEqual(session.changeCount, 1)
        session.undo()
        XCTAssertEqual(session.song.chordPro, song.chordPro)
    }

    /// PLS-777: the leader times the chart from a recording that sings the chorus twice and saves it, then adds a Bm over "Lord," in the chorus's
    /// last line, which takes that line's beats away, and presses Time chords again: the chart keeps its order, and the chorus is played again 144
    /// beats in, where the recording sings it, as after the first timing.
    func testAChordAddedBeforeTheRepeatIsTimedSoTheRepeatStaysWhereTheRecordingSingsIt() throws {
        let twice = try XCTUnwrap(TimedLyrics(lrc: ChordTimingTests.lrcWithTheChorusTwice))
        var first = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        guard case .timed = first.timeChords(from: twice) else { return XCTFail("the chart was not timed") }
        var saved = song
        saved.chordPro = first.song.chordPro
        var session = ChartEditSession(song: saved, marks: [], scope: .all, mayChangeTeam: true)
        XCTAssertTrue(session.addChord("Bm", at: ChartWordTarget(anchor: InkAnchor(section: 1, line: 4, segment: 1), offset: 27, text: "Lord, ")))
        let edited = session.song.chart.sections[1].lines[4]
        XCTAssertEqual(edited.segments.compactMap(\.chord), ["G", "D", "Bm", "A", "D"])
        XCTAssertNil(edited.beats, "the chord edit took the line's beats")
        let result = session.timeChords(from: twice)
        guard case .timed(_, _, let repeats, let ordered) = result else { return XCTFail("expected timed, got \(result)") }
        XCTAssertEqual(repeats, 0)
        XCTAssertFalse(ordered)
        let chart = session.song.chart
        XCTAssertEqual(chart.order, ["Verse 1", "Chorus", "Chorus"])
        let timeline = try XCTUnwrap(ChordTimeline(sections: chart.sections.anchoredToChart.playing(in: chart.order), beatsPerBar: 4))
        XCTAssertEqual(timeline.entries.first { $0.replays != nil }?.start, 144)
    }

    /// PLS-779: the chart's saved order `Verse 1; Chorus` leaves out the intro row added after it was written, so it plays nothing. Time chords writes the
    /// recording's order over it in the same Undo step, Intro twice, and the chart's text is what timing the chart with no order line gives.
    func testAPlayOrderTheChartNoLongerFitsIsReplacedByTheRecordings() throws {
        let intro = ChordTimingTests.chart.replacingOccurrences(of: "{start_of_verse: Verse 1}", with: "{start_of_verse: Intro}\n| [D] | [G] |\n{end_of_verse}\n{start_of_verse: Verse 1}")
        var none = song, saved = song
        none.chordPro = intro
        saved.chordPro = intro.replacingOccurrences(of: "{time: 4/4}\n", with: "{time: 4/4}\n{x_order: Verse 1; Chorus}\n")
        var session = ChartEditSession(song: saved, marks: [], scope: .all, mayChangeTeam: true)
        let result = session.timeChords(from: lyrics)
        guard case .timed(_, _, let repeats, let ordered) = result else { return XCTFail("expected timed, got \(result)") }
        XCTAssertEqual(repeats, 1)
        XCTAssertTrue(ordered)
        XCTAssertEqual(session.song.chart.order, ["Intro", "Intro", "Verse 1", "Chorus"])
        var fresh = ChartEditSession(song: none, marks: [], scope: .all, mayChangeTeam: true)
        _ = fresh.timeChords(from: lyrics)
        XCTAssertEqual(session.song.chordPro, fresh.song.chordPro, "timed and ordered as the chart with no order line")
        XCTAssertEqual(session.changeCount, 1)
        session.undo()
        XCTAssertEqual(session.song.chordPro, saved.chordPro)
    }

    /// The saved order still names a bridge taken out of the chart, and the recording sings the chart as it is written: there is no order to write, so
    /// the line that plays nothing goes, and the chart's text is what timing it with no order line gives.
    func testAPlayOrderTheChartNoLongerFitsGoesWhenTheRecordingSingsTheChartAsWritten() throws {
        var saved = song
        saved.chordPro = ChordTimingTests.chart.replacingOccurrences(of: "{time: 4/4}\n", with: "{time: 4/4}\n{x_order: Verse 1; Bridge; Chorus}\n")
        var session = ChartEditSession(song: saved, marks: [], scope: .all, mayChangeTeam: true)
        let result = session.timeChords(from: lyrics)
        guard case .timed(_, _, _, let ordered) = result else { return XCTFail("expected timed, got \(result)") }
        XCTAssertFalse(ordered)
        XCTAssertNil(session.song.chart.order)
        XCTAssertFalse(session.song.chordPro.contains("{x_order"), "the line that plays nothing is still in the chart")
        var fresh = ChartEditSession(song: song, marks: [], scope: .all, mayChangeTeam: true)
        _ = fresh.timeChords(from: lyrics)
        XCTAssertEqual(session.song.chordPro, fresh.song.chordPro, "timed as the chart with no order line")
    }

    /// PLS-775: a chart that writes the chorus before the verse the recording sings first gets the recording's order in one step, is drawn as it is
    /// written, and the message says the play order was added although no section is played twice.
    func testAChartSungInAnotherOrderGetsThatOrderAndTheMessageSaysSo() throws {
        var chorusFirst = song
        chorusFirst.chordPro = ChordTimingTests.chorusFirst
        var session = ChartEditSession(song: chorusFirst, marks: [], scope: .all, mayChangeTeam: true)
        let result = session.timeChords(from: lyrics)
        guard case .timed(let timed, let chords, let repeats, let ordered) = result else { return XCTFail("expected timed, got \(result)") }
        XCTAssertEqual(repeats, 0)
        XCTAssertTrue(ordered)
        XCTAssertEqual(session.song.chart.order, ["Verse 1", "Chorus"])
        XCTAssertEqual(session.song.chart.sections.map(\.label), ["Chorus", "Verse 1"], "the chart is drawn as it is written")
        XCTAssertEqual(session.changeCount, 1)
        var run = ChordTimingRun()
        run.handle(.start)
        run.handle(.timed(start: 1, chords: timed, of: chords, repeats: repeats, ordered: ordered))
        XCTAssertEqual(run.message, "Timed \(timed) of \(chords) chords from the recording and added its play order. Check them, then Save.")
    }
}
