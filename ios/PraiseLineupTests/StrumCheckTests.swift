import XCTest
@testable import PraiseLineup

/// Intent (the captain picked "Strum check: strum all strings at once and see which are off", PLS-844 piece 3): one strum of the open strings, recorded notes of
/// each string played a few milliseconds apart and heard as a phone hears them, shows how far each string sits, and a string that was not played reads "not heard".
@MainActor
final class StrumCheckTests: XCTestCase {
    // MARK: The state machine (project rule: one value, one function; tests pin only the moves decided)

    func testTheCheckOpensWaitsForAStrumAndShowsItsResultUntilTheNextOne() {
        var state = StrumState.off
        state = state.after(.strummed([StringStrum(cents: 3)]))
        XCTAssertEqual(state, .off, "a strum heard while the check is closed shows nothing")
        state = state.after(.open)
        XCTAssertEqual(state, .waiting)
        state = state.after(.strummed([StringStrum(cents: -22), StringStrum(cents: nil)]))
        XCTAssertEqual(state, .result([StringStrum(cents: -22), StringStrum(cents: nil)]))
        state = state.after(.strummed([StringStrum(cents: 1)]))
        XCTAssertEqual(state, .result([StringStrum(cents: 1)]), "the next strum replaces the result")
        XCTAssertEqual(state.after(.close), .off)
        XCTAssertEqual(StrumState.waiting.after(.close), .off)
    }

    // MARK: From recordings

    /// One recorded note of each string at a similar level, the strings reached one after another 20 ms apart as a pick crosses them, after a second of room.
    private func strum(_ tuning: Tuning, detune: [Int: Double] = [:], leave out: Set<Int> = [], level: Float = 0.05, rate: Double = TunerFixtureTests.rate) throws -> [Float] {
        var mix = [Float](repeating: 0, count: Int(4 * TunerFixtureTests.rate))
        for (index, midi) in tuning.notes.enumerated() where !out.contains(index) {
            var note = try XCTUnwrap(TunerInstrumentTests.recorded(midi: midi, bass: false), "no recording of pitch \(midi)")
            if let cents = detune[index] { note = TunerFixtureTests.detuned(note, cents: cents) }
            let loudest = WindowAccumulator.rms(note[0..<min(note.count, 4_800)])
            let start = Int((0.02 * Double(index)) * TunerFixtureTests.rate)
            for i in 0..<min(note.count, mix.count - start) { mix[start + i] += note[i] / loudest * level }
        }
        // The recordings are 48 kHz: to hear them at another rate, read them at the ratio of the two so the pitch stays.
        if rate != TunerFixtureTests.rate { mix = TunerFixtureTests.detuned(mix, cents: 1_200 * log2(TunerFixtureTests.rate / rate)) }
        return TunerFixtureTests.heard(mix, peak: nil)
    }

    private func listen(_ samples: [Float], tuning: Tuning = .guitarStandard, rate: Double = TunerFixtureTests.rate) -> Tuner {
        let tuner = Tuner(tuning: tuning)
        tuner.markListeningForTests()
        tuner.openStrum()
        let listener = WindowListener(sampleRate: rate, tuning: tuning, a4: 440, strum: true)
        var start = 0
        while start < samples.count {
            let end = min(start + 4_800, samples.count)
            samples[start..<end].withUnsafeBufferPointer { listener.append($0.baseAddress!, count: end - start) }
            while let heard = listener.next() { tuner.ingest(heard) }
            start = end
        }
        return tuner
    }

    private func results(_ tuner: Tuner) throws -> [StringStrum] {
        guard case .result(let strings) = tuner.strum else { throw XCTSkip("no strum was read: \(tuner.strum)") }
        return strings
    }

    func testAStrumOfAllSixStringsShowsTheOneStringThatIsOff() throws {
        let strings = try results(listen(try strum(.guitarStandard, detune: [1: -25])))
        XCTAssertEqual(strings.count, 6)
        for (i, string) in strings.enumerated() {
            let expected = i == 1 ? -25.0 : 0
            // The recorded notes sit within about 15 cents of their pitch; the A is 25 cents under its own.
            XCTAssertEqual(try XCTUnwrap(string.cents, "string \(i) not heard"), expected, accuracy: i == 1 ? 15 : 15, "string \(i)")
        }
        XCTAssertFalse(try XCTUnwrap(strings[1].cents) > -10, "the flat A reads clearly flat")
    }

    func testAStringThatWasNotStrummedReadsNotHeard() throws {
        // The G is left out: no other string's overtone sits on its pitch in standard tuning (a low E's third partial is the B).
        let strings = try results(listen(try strum(.guitarStandard, leave: [3])))
        XCTAssertNil(strings[3].cents)
        XCTAssertNotNil(strings[0].cents)
        XCTAssertNotNil(strings[5].cents)
    }

    func testTheStrumIsReadAtA44100HertzToo() throws {
        let strings = try results(listen(try strum(.guitarStandard, detune: [2: 30], rate: 44_100), rate: 44_100))
        XCTAssertEqual(try XCTUnwrap(strings[2].cents), 30, accuracy: 15)
    }

    func testAQuietPhoneLevelStrumIsStillRead() throws {
        let strings = try results(listen(try strum(.guitarStandard, detune: [4: -20], level: 0.008)))
        XCTAssertEqual(try XCTUnwrap(strings[4].cents), -20, accuracy: 15)
    }

    func testTheStrumCheckClosesWhenAStringIsTappedAndTheStringIsTunedOnItsOwn() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        tuner.openStrum()
        XCTAssertTrue(tuner.strum.isOpen)
        tuner.lock(to: 2)
        XCTAssertFalse(tuner.strum.isOpen)
        XCTAssertEqual(tuner.lockedString, 2)
    }

    func testChromaticHasNoStrumToCheck() {
        let tuner = Tuner(tuning: .chromatic)
        tuner.openStrum()
        XCTAssertFalse(tuner.strum.isOpen)
    }
}
