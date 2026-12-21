import AVFoundation
import XCTest

@testable import ChordKit
@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-751, the plan the captain approved): on the song page a person loops one section by tapping its tag, and a tempo ladder starts
/// at 80% of the target tempo, raises the click 2 BPM after each pass and stops at the target; Again, or a pedal press, keeps the tempo for
/// one more pass; start and step are adjustable; the tempo reached is saved as the person's practice tempo, never the team's.
final class PracticeLoopTests: XCTestCase {
    /// Loops the chorus (section 1) of a song whose tempo is 100.
    private func looping() -> PracticeLoop {
        var loop = PracticeLoop()
        loop.handle(.tagTapped(section: 1))
        XCTAssertEqual(loop.handle(.loop), [.loop(section: 1), .count(.loop)])
        return loop
    }

    func testATagTapOffersLoopAndLoopPlaysThatSection() {
        var loop = PracticeLoop()
        loop.handle(.tagTapped(section: 2))
        XCTAssertEqual(loop.state, .offered(section: 2))
        loop.handle(.offerExpired)
        XCTAssertEqual(loop.state, .off)
        loop.handle(.tagTapped(section: 1))
        XCTAssertEqual(loop.handle(.loop), [.loop(section: 1), .count(.loop)])
        XCTAssertEqual(loop.state, .looping(section: 1, passes: 0, ladder: nil))
    }

    func testTheLadderStartsAtEightyPercentOfTheTargetAndClimbsTwoAPassToTheTarget() {
        var loop = looping()
        XCTAssertEqual(loop.handle(.ladder(on: true, target: 100, saved: nil)), [.tempo(80), .count(.ladder)])
        var heard: [Int] = []
        for _ in 0..<12 {
            heard += loop.handle(.passEnded).compactMap { if case .reached(let bpm) = $0 { bpm } else { nil } }
        }
        XCTAssertEqual(heard, [82, 84, 86, 88, 90, 92, 94, 96, 98, 100], "two more each pass, and nothing past the target")
        XCTAssertEqual(loop.ladder?.reached, true)
    }

    func testTheNextSessionStartsAtTheTempoReachedLastTime() {
        var loop = looping()
        XCTAssertEqual(loop.handle(.ladder(on: true, target: 100, saved: 90)), [.tempo(90), .count(.ladder)])
    }

    func testAgainKeepsTheTempoForOneMorePassOnly() {
        var loop = looping()
        loop.handle(.ladder(on: true, target: 100, saved: nil))
        loop.handle(.again)
        loop.handle(.again)
        XCTAssertEqual(loop.handle(.passEnded), [], "the pass after a mistake stays at 80, however often Again was pressed")
        XCTAssertEqual(loop.handle(.passEnded), [.reached(82)])
    }

    func testStartAndStepCanBeChanged() {
        var loop = looping()
        loop.handle(.ladder(on: true, target: 100, saved: nil))
        XCTAssertEqual(loop.handle(.setStart(70)), [.tempo(70)])
        loop.handle(.setStep(5))
        XCTAssertEqual(loop.handle(.passEnded), [.reached(75)])
        XCTAssertEqual(loop.handle(.setStart(130)), [.tempo(100)], "a start past the target is the target")
    }

    func testClosingTheLoopPlaysTheSongThrough() {
        var loop = looping()
        XCTAssertEqual(loop.handle(.stop), [.endLoop])
        XCTAssertEqual(loop.state, .off)
    }

    func testATapOnAnotherTagWhileLoopingLoopsThatSection() {
        var loop = looping()
        loop.handle(.passEnded)
        XCTAssertEqual(loop.handle(.tagTapped(section: 2)), [.loop(section: 2)])
        XCTAssertEqual(loop.state, .looping(section: 2, passes: 0, ladder: nil))
    }

    /// Intent (PLS-751 part 1, measure practice): each practice start sends one anonymous count, the loop and the ladder among them. A count
    /// is a start: Loop pressed, or the ladder turned on. A pass, Again, a new start or step, or a move to another section is not one.
    func testEachLoopAndLadderStartIsCountedOnceAndNothingElseIs() {
        var loop = PracticeLoop()
        var counted: [AnalyticsPractice] = []
        func send(_ event: PracticeLoop.Event) {
            counted += loop.handle(event).compactMap { if case .count(let tool) = $0 { tool } else { nil } }
        }
        send(.tagTapped(section: 1))
        send(.loop)
        send(.passEnded)
        send(.tagTapped(section: 2))
        send(.ladder(on: true, target: 100, saved: nil))
        send(.again)
        send(.passEnded)
        send(.setStart(70))
        send(.setStep(4))
        send(.passEnded)
        send(.tagTapped(section: 0))
        send(.ladder(on: false, target: 100, saved: nil))
        send(.ladder(on: true, target: 100, saved: nil))
        send(.stop)
        send(.tagTapped(section: 0))
        send(.loop)
        XCTAssertEqual(counted, [.loop, .ladder, .ladder, .loop])
    }

    // MARK: The click and band

    private let song = """
        {start_of_verse: Verse 1}
        [C]Sing [G]out
        {x_beats: 4 4}
        {end_of_verse}
        {start_of_chorus: Chorus}
        [F]Praise [Am]Him
        {x_beats: 4 4}
        {end_of_chorus}
        {start_of_verse: Verse 2}
        [D]Sing [Em]on
        {x_beats: 4 4}
        {end_of_verse}
        """

    func testASectionLoopsFromItsFirstBeatToWhereTheNextOpens() throws {
        let timeline = try XCTUnwrap(ChordTimeline(sections: ChordPro.parse(song).sections.anchoredToChart, beatsPerBar: 4))
        XCTAssertEqual(timeline.sectionBeats(1), 8..<16)
        XCTAssertEqual(timeline.sectionBeats(2), 16..<24)
    }

    /// The click goes to the chorus's first beat at the next bar and plays its eight beats again and again, counting each pass, until the loop ends.
    /// On an offline engine, without the audio session, as in `ChordTimelineTests`.
    @MainActor func testTheClickPlaysTheLoopAgainAndAgainAndCountsItsPasses() throws {
        let sampleRate = 48_000.0
        let suite = "practice-loop-click"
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
        metronome.start(owner: .song, bpm: 120, time: "4/4", countInBars: 0, sound: .click)
        defer { metronome.stop() }
        // A beat every half second from 0.1 s: song beat 1 sounds at 0.6 s.
        try render(seconds: 0.7)
        XCTAssertEqual(metronome.songBeat(), 1)
        metronome.loop(8..<16)
        try render(seconds: 0.3)
        XCTAssertEqual(metronome.songBeat(), 8, "the loop starts at the chorus's first beat")
        XCTAssertEqual(metronome.loopPasses(for: .song), 0)
        try render(seconds: 4)
        XCTAssertEqual(metronome.songBeat(), 8, "eight beats later the chorus starts again")
        XCTAssertEqual(metronome.loopPasses(for: .song), 1)
        try render(seconds: 4)
        XCTAssertEqual(metronome.loopPasses(for: .song), 2)
        metronome.loop(nil)
        try render(seconds: 0.3)
        XCTAssertNil(metronome.loopPasses(for: .song))
        XCTAssertEqual(metronome.songBeat(), 12, "the song plays on from the next bar")
        try render(seconds: 2.0)
        XCTAssertEqual(metronome.songBeat(), 16, "and on into Verse 2")
    }
}
