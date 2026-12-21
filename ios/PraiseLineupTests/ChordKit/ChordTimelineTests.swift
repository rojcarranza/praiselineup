import AVFoundation
import XCTest

@testable import ChordKit
@testable import PracticeAudio
@testable import PraiseLineup

/// Chord lights on the beat (PRD 6.3, Q16): beats per chord entered once in the song editor, and the chord sounding found from the click's beat.
final class ChordTimelineTests: XCTestCase {
    private let amazing = """
        {title: Amazing Grace}
        {time: 3/4}
        {start_of_verse: Verse 1}
        A[G]mazing [G7]grace, how [C]sweet the [G]sound
        {x_beats: 3 3 6 3}
        That [G]saved a [Em]wretch like [D]me
        {x_beats: 3 6 3}
        {end_of_verse}
        {start_of_chorus: Chorus}
        [C]Praise [G]Him
        {end_of_chorus}
        {chorus: Chorus (2x)}
        """

    private func timeline(_ text: String, beatsPerBar: Int = 3) -> ChordTimeline? {
        ChordTimeline(sections: ChordPro.parse(text).sections.anchoredToChart, beatsPerBar: beatsPerBar)
    }

    func testBeatsLineBelongsToTheChartLineAboveItAndRoundTrips() {
        let song = ChordPro.parse(amazing)
        XCTAssertEqual(song.sections[0].lines.map(\.beats), [[3, 3, 6, 3], [3, 6, 3]])
        XCTAssertEqual(ChordPro.parse(ChordPro.write(song)).sections[0].lines.map(\.beats), [[3, 3, 6, 3], [3, 6, 3]])
    }

    func testBeatsThatNoLongerMatchTheChordsAreIgnored() {
        let song = ChordPro.parse("{start_of_verse}\n[G]one [D]two\n{x_beats: 4 4 4}\n{end_of_verse}")
        XCTAssertNil(song.sections[0].lines[0].beats)
        XCTAssertNil(ChordPro.parse("{start_of_verse}\n[G]one [D]two\n{x_beats: 4 nine}\n{end_of_verse}").sections[0].lines[0].beats)
    }

    func testChordsPlayTheirBeatsInSongOrderAndRepeatsKeepTime() throws {
        let t = try XCTUnwrap(timeline(amazing))
        XCTAssertEqual(t.entries.prefix(7).map(\.beats), [3, 3, 6, 3, 3, 6, 3])
        XCTAssertEqual(t.entries.prefix(7).map(\.start), [0, 3, 6, 12, 15, 18, 24])
        // The chorus: guessed from its words (a bar of 3 has no half, so each of its two chords gets a bar), then "Chorus (2x)" plays it twice with no chord to light.
        XCTAssertEqual(t.entries[7].beats, 3)
        XCTAssertEqual(t.entries[8].beats, 3)
        XCTAssertNil(t.entries[9].anchor)
        XCTAssertEqual(t.entries[9].beats, 12)
        XCTAssertEqual(t.totalBeats, 27 + 6 + 12)
    }

    func testAChorusWrittenOutAgainFoldsOntoTheFirstWhoseBeatsItKeeps() throws {
        let text = "{start_of_chorus: Chorus}\n[C]Praise [G]Him\n{x_beats: 2 4}\n{end_of_chorus}\n{start_of_chorus: Chorus}\n[C]Praise [G]Him\n{end_of_chorus}"
        let sections = ChordPro.parse(text).sections.anchoredToChart
        XCTAssertEqual(sections.count, 2)
        XCTAssertEqual(sections[1].repeatOf, "Chorus", "beats say how long a chord is held, not what is sung")
        let t = try XCTUnwrap(timeline(text, beatsPerBar: 4))
        XCTAssertEqual(t.entries.map(\.beats), [2, 4, 6], "the repeat plays as long as the first chorus, not a bar a chord")
    }

    func testAChorusWrittenOutAgainWithBeatsOfItsOwnStaysWrittenOut() throws {
        let chorus = "{start_of_chorus: Chorus}\n[C]Praise [G]Him\n"
        let own = chorus + "{end_of_chorus}\n" + chorus + "{x_beats: 4 8}\n{end_of_chorus}"
        XCTAssertNil(ChordPro.parse(own).sections.anchoredToChart[1].repeatOf, "beats entered only on the second copy are kept")
        XCTAssertEqual(try XCTUnwrap(timeline(own, beatsPerBar: 4)).entries.map(\.beats), [2, 2, 4, 8], "the first chorus is guessed from its words")
        let different = chorus + "{x_beats: 2 4}\n{end_of_chorus}\n" + chorus + "{x_beats: 4 8}\n{end_of_chorus}"
        XCTAssertEqual(try XCTUnwrap(timeline(different, beatsPerBar: 4)).entries.map(\.beats), [2, 4, 4, 8], "a held last chorus keeps its own timing")
        let same = chorus + "{x_beats: 2 4}\n{end_of_chorus}\n" + chorus + "{x_beats: 2 4}\n{end_of_chorus}"
        XCTAssertEqual(ChordPro.parse(same).sections.anchoredToChart[1].repeatOf, "Chorus")
    }

    func testChordSoundingAtABeat() throws {
        let t = try XCTUnwrap(timeline(amazing))
        func chord(_ beat: Int) -> Int? { t.entry(atBeat: beat)?.anchor?.segment }
        // "A" is the line's first segment and has no chord, so [G] is segment 1.
        XCTAssertEqual(chord(0), 1)  // A[G]mazing
        XCTAssertEqual(chord(2), 1)
        XCTAssertEqual(chord(3), 2)  // G7
        XCTAssertEqual(chord(11), 3)  // C holds six beats
        XCTAssertEqual(t.entry(atBeat: 12)?.anchor, InkAnchor(section: 0, line: 0, segment: 4))
        XCTAssertEqual(t.entry(atBeat: 15)?.anchor, InkAnchor(section: 0, line: 1, segment: 1))
        XCTAssertNil(t.entry(atBeat: -1))
        XCTAssertNil(t.entry(atBeat: t.totalBeats))
    }

    func testSongWithNoChordHasNoTimeline() {
        XCTAssertNil(timeline("{start_of_verse}\nAmazing grace\n{end_of_verse}"))
        XCTAssertNotNil(timeline("{start_of_verse}\nA[G]mazing [G7]grace\n{end_of_verse}"), "no beats entered: guessed from the words")
    }

    func testBarRowsAreTimedByTheirHeldBeats() throws {
        let t = try XCTUnwrap(timeline("{start_of_verse: Intro}\n| [C] / / / | [Dsus] / [D] / |\n{end_of_verse}", beatsPerBar: 4))
        XCTAssertEqual(t.entries.map(\.beats), [4, 2, 2])
        XCTAssertEqual(t.entries.map { $0.anchor?.segment }, [0, 1, 2])
    }

    func testBarsWithAChordABeatOrLessFillTheBar() throws {
        let t = try XCTUnwrap(timeline("{start_of_verse: Intro}\n| [G] | [D] [A] |\n| [C] [D] [Em] |\n{end_of_verse}", beatsPerBar: 4))
        XCTAssertEqual(t.entries.map(\.beats), [4, 2, 2, 1, 1, 2])
        XCTAssertEqual(t.entries.map(\.start), [0, 4, 6, 8, 9, 10])
        XCTAssertEqual(t.entries.map { $0.anchor?.segment }, [0, 1, 2, 0, 1, 2])
    }

    func testAHoldBeforeTheFirstChordKeepsItsTime() throws {
        let t = try XCTUnwrap(timeline("{start_of_verse: Intro}\n| / / / / | [C] / / / |\n{end_of_verse}", beatsPerBar: 4))
        XCTAssertEqual(t.entries.map(\.beats), [4, 4])
        XCTAssertEqual(t.entries.map { $0.anchor?.segment }, [nil, 0])
        XCTAssertNil(t.entry(atBeat: 2)?.anchor)
        XCTAssertEqual(t.entry(atBeat: 4)?.anchor?.segment, 0)
    }

    // MARK: The click's beat

    func testSongBeatCountsLightsAfterTheCountIn() {
        let four = Meter(time: "4/4")
        let six = Meter(time: "6/8")
        // The click plays a step a beat: one bar of count-in is 4 steps.
        XCTAssertEqual(MetronomeEngine.songBeat(index: 4, countInTicks: 4, meter: four, sound: .click), 0)
        XCTAssertEqual(MetronomeEngine.songBeat(index: 9, countInTicks: 4, meter: four, sound: .click), 5)
        // 6/8 plays six steps a bar and shows six lights.
        XCTAssertEqual(MetronomeEngine.songBeat(index: 6 + 5, countInTicks: 6, meter: six, sound: .click), 5)
        // A drum beat plays eighth notes: two steps a light.
        XCTAssertEqual(MetronomeEngine.songBeat(index: 8 + 5, countInTicks: 8, meter: four, sound: .drums), 2)
    }

    /// A new sound, or headphones put in, starts the click again from the top of a bar with no count-in: the song carries on from the next bar,
    /// not from its first chord. On an offline engine, without the audio session, as in `MetronomeSoundTests`.
    @MainActor func testSongBeatCarriesOnWhenTheClickResumes() throws {
        let sampleRate = 48_000.0
        let suite = "chord-timeline-resume"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let offline = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        try offline.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        func render(seconds: Double) throws {
            var left = AVAudioFrameCount(seconds * sampleRate)
            while left > 0 {
                let frames = min(left, 4_096)
                XCTAssertEqual(try offline.renderOffline(frames, to: block), .success)
                left -= frames
            }
            RunLoop.main.run(until: .now + MetronomeEngine.schedulingInterval * 2.5)
        }
        let metronome = MetronomeEngine(defaults: defaults, engine: offline, managesSession: false)
        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 1, sound: .click)
        defer { metronome.stop() }
        // A beat every half second from 0.1 s: four count-in beats, then song beat 1 sounds at 3 s.
        try render(seconds: 3)
        XCTAssertEqual(metronome.songBeat(), 1)
        metronome.sound = .drums
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 4, "the first beat of the next bar, not the song's first beat")
        try render(seconds: 0.5)
        XCTAssertEqual(metronome.songBeat(), 5)
        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 0, sound: .click)
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 0, "starting again starts the song again")

        // Late in a bar's last beat the next bar's first beat is already queued, but it has not sounded: the song carries on from that bar.
        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 1, sound: .click)
        try render(seconds: 3.95)
        XCTAssertEqual(metronome.songBeat(), 3)
        metronome.sound = .click == metronome.sound ? .soft : .click
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 4, "the bar after the one sounding, not the one after the queued beat")

        // Late in the count-in's last beat the song's first beat is queued: the song still starts from its first bar.
        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 1, sound: .click)
        try render(seconds: 1.95)
        XCTAssertNil(metronome.songBeat(), "still counting in")
        metronome.sound = .click == metronome.sound ? .soft : .click
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 0)

        // Headphones put in: the system stops the engine and says its configuration changed, and the click resumes on its own.
        metronome.start(owner: .tools, bpm: 120, time: "4/4", countInBars: 1, sound: .click)
        try render(seconds: 4.5)
        XCTAssertEqual(metronome.songBeat(), 4)
        offline.stop()
        XCTAssertNil(metronome.songBeat(), "a stopped engine cannot say which beat sounds")
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: offline)
        RunLoop.main.run(until: .now + MetronomeEngine.schedulingInterval)
        XCTAssertTrue(offline.isRunning, "the click started the engine again")
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 8, "the bar after the one heard before the engine stopped")
    }

    // MARK: The song editor

    func testEditorSetsBeatsOneChordAtATimeAndClearsThem() throws {
        var draft = SongEditorDraft()
        draft.time = "3/4"
        draft.text = "{start_of_verse: Verse 1}\nA[G]mazing [G7]grace\n{comment: softly}\n[C]Next\n{end_of_verse}"
        XCTAssertEqual(draft.beatsLines.map(\.beats), [[3, 3], [3]], "the guess from the words, in whole bars (3/4 has no half bar)")
        XCTAssertFalse(draft.beatsLines[0].entered)
        draft.setBeats(section: 0, line: 0, chord: 1, to: 6)
        XCTAssertEqual(draft.beatsLines[0].beats, [3, 6])
        XCTAssertTrue(draft.beatsLines[0].entered)
        XCTAssertEqual(draft.text.components(separatedBy: "\n")[2], "{x_beats: 3 6}", "right under its line, above the comment")
        XCTAssertEqual(draft.chart.sections[0].lines[0].note, "softly")
        draft.setBeats(section: 0, line: 0, chord: 0, to: 2)
        XCTAssertEqual(draft.text.components(separatedBy: "\n").filter { $0.hasPrefix("{x_beats") }, ["{x_beats: 2 6}"])
        XCTAssertEqual(draft.beatsLines[1].beats, [3], "another line is untouched")
        draft.clearBeats(section: 0, line: 0)
        XCTAssertFalse(draft.text.contains("x_beats"))
        // It reaches the saved chart, so every device and the song page read the same beats.
        draft.title = "T"
        draft.writers = "W"
        draft.copyright = "C"
        draft.setBeats(section: 0, line: 1, chord: 0, to: 4)
        XCTAssertEqual(draft.song(existing: nil, id: "t").chart.sections[0].lines[1].beats, [4])
    }

    func testBeatsKeepEachWindowsLineBreakAsOne() {
        let text = "[G]one [D]two\r\n[C]three\r\n"
        let set = ChordPro.settingBeats(in: text, section: 0, line: 0, to: [2, 2])
        XCTAssertEqual(set, "[G]one [D]two\r\n{x_beats: 2 2}\r\n[C]three\r\n")
        let song = ChordPro.parse(set)
        XCTAssertEqual(song.sections.count, 1, "no blank line comes between the lines, so they stay one section")
        XCTAssertEqual(song.sections[0].lines.map(\.beats), [[2, 2], nil])
        XCTAssertEqual(ChordPro.settingBeats(in: set, section: 0, line: 1, to: [4]), "[G]one [D]two\r\n{x_beats: 2 2}\r\n[C]three\r\n{x_beats: 4}\r\n")
        XCTAssertEqual(ChordPro.settingBeats(in: set, section: 0, line: 0, to: nil), text)
        XCTAssertEqual(ChordPro.settingBeats(in: "[G]one", section: 0, line: 0, to: [4]), "[G]one\n{x_beats: 4}", "a chart without a line break gets one")
    }

    // MARK: Timing the chart can hold (PLS-706 part 1)

    /// Praise You Anywhere as typed from the screenshot of the captain's chart: a dash row with no bar lines, and a lyric line with no chord.
    private let praise = """
        {start_of_verse: Intro}
        [B] – [Ema9] –
        {end_of_verse}
        {start_of_verse: Verse 2}
        Sometimes you've gotta [B]shout it
        From the mountain, louder in the valley
        {end_of_verse}
        """

    func testARowOfDashesWithNoBarLinesIsOneBoxABar() throws {
        let t = try XCTUnwrap(timeline(praise, beatsPerBar: 4))
        XCTAssertEqual(t.entries.prefix(2).map(\.beats), [8, 8], "B and its dash, Ema9 and its dash: two bars each")
        XCTAssertEqual(t.entries.prefix(2).map(\.start), [0, 8])
        XCTAssertEqual(BarRow(ChartLineModel("[C] / / /"), beatsPerBar: 4)?.bars, [["C", nil, nil, nil]], "slashes still hold a beat")
        XCTAssertEqual(BarRow(ChartLineModel("[B] – [Ema9] –"), beatsPerBar: 4)?.bars.map { BarRow.cells(of: $0) }, [["B"], [nil], ["Ema9"], [nil]])
    }

    func testBeatsUnderABarRowGiveEachStruckChordItsOwnLength() throws {
        let intro = "{start_of_verse: Intro}\n[B] – [Ema9] –\n{x_beats: 16 12}\n{end_of_verse}"
        XCTAssertEqual(ChordPro.parse(intro).sections[0].lines[0].beats, [16, 12])
        let t = try XCTUnwrap(timeline(intro, beatsPerBar: 4))
        XCTAssertEqual(t.entries.map(\.beats), [16, 12])
        XCTAssertEqual(t.totalBeats, 28, "a 7-bar intro")
        let bars = try XCTUnwrap(timeline("{start_of_verse}\n| [C] / / / | [D] / / / |\n{x_beats: 6 2}\n{end_of_verse}", beatsPerBar: 4))
        XCTAssertEqual(bars.entries.map(\.beats), [6, 2])
        XCTAssertEqual(ChordPro.parse(ChordPro.write(ChordPro.parse(intro))).sections[0].lines[0].beats, [16, 12], "round trip")
        XCTAssertNil(
            ChordPro.parse("{start_of_verse}\n| [C] / / / | [D] / / / |\n{x_beats: 6}\n{end_of_verse}").sections[0].lines[0].beats, "one number for two chords")
    }

    func testBeatsReachBeyondThirtyTwo() {
        XCTAssertEqual(ChordPro.parseBeats("64 256"), [64, 256])
        XCTAssertNil(ChordPro.parseBeats("257"))
        XCTAssertNil(ChordPro.parseBeats("0"))
    }

    func testALineWithNoChordKeepsTheChordBeforeItSounding() throws {
        let t = try XCTUnwrap(timeline(praise, beatsPerBar: 4))
        // Intro 16 beats; the first line is 9 syllables (three bars) and the chordless one 10 (three bars): the chord holds both.
        let shout = try XCTUnwrap(t.entries.last)
        XCTAssertEqual(shout.chord, "B")
        XCTAssertEqual(shout.beats, 12 + 12, "its own line plus the chordless line, whose length is not lost")
        XCTAssertEqual(t.totalBeats, 16 + 24)
        XCTAssertNil(
            timeline("{start_of_verse}\nWords first\n[C]then a chord\n{end_of_verse}", beatsPerBar: 4)?.entries.first.flatMap { $0.start == 0 ? nil : $0 },
            "words before any chord add no time")
    }

    func testBeatsUnderASungLineWithAHeldBeatCountEveryBracketedChord() throws {
        let text = "{start_of_verse}\n[G]Holy [/]holy [D]Lord\n{x_beats: 4 2 2}\n{end_of_verse}"
        XCTAssertEqual(ChordPro.parse(text).sections[0].lines[0].beats, [4, 2, 2], "a lyric line is not a bar row, so its hold is one of its three chords")
        XCTAssertEqual(try XCTUnwrap(timeline(text, beatsPerBar: 4)).entries.map(\.beats), [4, 2, 2])
        var draft = SongEditorDraft()
        draft.text = text
        XCTAssertEqual(draft.beatsLines.map(\.entered), [true])
        draft.setBeats(section: 0, line: 0, chord: 0, to: 8)
        XCTAssertEqual(draft.beatsLines.map(\.beats), [[8, 2, 2]], "the next entry sticks too")
    }

    func testALineWithNoChordAfterARepeatDoesNotPlayTheRepeatAgain() throws {
        let text =
            "{start_of_chorus: Chorus}\n[C]Praise [G]Him\n{x_beats: 2 4}\n{end_of_chorus}\n{chorus: Chorus (2x)}\n{start_of_verse: Verse 3}\nHoly holy holy\n{end_of_verse}"
        let t = try XCTUnwrap(timeline(text, beatsPerBar: 4))
        XCTAssertEqual(t.entries[2].beats, 12, "the repeat plays the 6-beat chorus twice")
        XCTAssertEqual(t.played.map(\.chord), ["C", "G", "C", "G", "C", "G", nil], "the chorus three times in all: once, then twice for the repeat")
        let verse = try XCTUnwrap(t.entries.last)
        XCTAssertNil(verse.anchor)
        XCTAssertEqual(verse.start, 18)
        XCTAssertEqual(t.totalBeats, verse.end)
    }

    func testALineWithNoChordOpeningASectionLeavesTheSectionBeforeItsOwnLength() throws {
        let text =
            "{start_of_chorus: Chorus}\n[C]Praise [G]Him\n{x_beats: 2 4}\n{end_of_chorus}\n{start_of_verse: Verse 2}\nHoly holy holy\n{end_of_verse}\n{chorus: Chorus}"
        let t = try XCTUnwrap(timeline(text, beatsPerBar: 4))
        XCTAssertEqual(t.entries.prefix(2).map(\.end), [2, 6], "the chorus still ends on beat 6")
        let verse = t.entries[2]
        XCTAssertEqual(verse.chord, "G", "G keeps sounding through the verse")
        XCTAssertEqual(verse.anchor, t.entries[1].anchor, "and stays lit")
        XCTAssertEqual(verse.start, 6)
        let repeated = t.played.filter { $0.start >= verse.end }
        XCTAssertEqual(repeated.map(\.chord), ["C", "G"], "the repeated chorus plays both its chords")
        XCTAssertEqual(repeated.map(\.beats), [2, 4])
    }

    func testBarRowsHaveNothingToEnter() {
        var draft = SongEditorDraft()
        draft.text = "{start_of_verse}\n| [C] / / / | [G] / / / |\n[Am]plain\n{end_of_verse}"
        XCTAssertEqual(draft.beatsLines.map(\.chords), [["Am"]])
    }
}
