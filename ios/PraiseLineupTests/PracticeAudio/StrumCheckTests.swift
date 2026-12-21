// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.

import XCTest

@testable import PracticeAudio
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
    private func strum(_ tuning: Tuning, detune: [Int: Double] = [:], leave out: Set<Int> = [], level: Float = 0.05, rate: Double = TunerFixtureTests.rate)
        throws -> [Float]
    {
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

    private struct StrumNotRead: Error {}

    private static func offset(of tuning: Tuning, _ string: Int) -> Double { TunerInstrumentTests.recordedOffsets[false]?[tuning.notes[string]] ?? 0 }

    private func results(_ tuner: Tuner) throws -> [StringStrum] {
        guard case .result(let strings) = tuner.strum else {
            XCTFail("no strum was read: \(tuner.strum)")
            throw StrumNotRead()
        }
        return strings
    }

    func testAStrumOfAllSixStringsShowsTheOneStringThatIsOff() throws {
        let strings = try results(listen(try strum(.guitarStandard, detune: [1: -25])))
        XCTAssertEqual(strings.count, 6)
        for (i, string) in strings.enumerated() {
            // Each recording sits its own measured distance from its pitch (`TunerInstrumentTests.recordedOffsets`); the A is 25 cents under that.
            XCTAssertEqual(
                try XCTUnwrap(string.cents, "string \(i) not heard"), Self.offset(of: Tuning.guitarStandard, i) + (i == 1 ? -25 : 0), accuracy: 8, "string \(i)"
            )
        }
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
        XCTAssertEqual(try XCTUnwrap(strings[2].cents), Self.offset(of: .guitarStandard, 2) + 30, accuracy: 8)
    }

    func testAQuietPhoneLevelStrumIsStillRead() throws {
        let strings = try results(listen(try strum(.guitarStandard, detune: [4: -20], level: 0.008)))
        XCTAssertEqual(try XCTUnwrap(strings[4].cents), Self.offset(of: .guitarStandard, 4) - 20, accuracy: 8)
    }

    /// Seeded white noise at the given RMS, from a fixed sequence.
    private func noise(seconds: Double, rms: Float) -> [Float] {
        var seed: UInt32 = 12_345
        let amplitude: Float = rms * 1.7320508
        var out = [Float](repeating: 0, count: Int(seconds * TunerFixtureTests.rate))
        for i in out.indices {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let unit: Float = Float(seed >> 8) / 16_777_216
            out[i] = (unit * 2 - 1) * amplitude
        }
        return out
    }

    /// A steady keyboard pad or amplifier hum: 110 Hz with its second and third partials, which sit on the guitar's A string and its top E.
    private func hum(seconds: Double) -> [Float] {
        let count = Int(seconds * TunerFixtureTests.rate)
        return (0..<count).map { i in
            let t = Double(i) / TunerFixtureTests.rate
            return Float(sin(2 * Double.pi * 110 * t) + sin(2 * Double.pi * 220 * t) + sin(2 * Double.pi * 330 * t)) * 0.01
        }
    }

    /// Intent (PLS-870 gate review, strum-false-onset): a capture's first window only sets the loudness, so a steady pitched sound that is louder than the floor's
    /// first guess (a hum whose partials sit on two strings) is not a strum. Without that guard the first window is an onset and the hum reads as strings; the
    /// two-string rule does not help, because the hum does sound as several strings.
    func testASteadyHumLouderThanTheFloorsFirstGuessLeavesTheWaitingPrompt() {
        XCTAssertEqual(listen(hum(seconds: 4)).strum, .waiting, "a steady hum is not a strum")
    }

    /// Intent (same finding): a cough or a door after a strum is a jump the capture notices, but it hears fewer than two strings, so the strum's result stays.
    func testABurstOfNoiseAfterAStrumKeepsItsResult() throws {
        let tuner = listen(try strum(.guitarStandard, detune: [1: -25]) + noise(seconds: 1, rms: 0.0032) + noise(seconds: 1.5, rms: 0.05))
        let strings = try results(tuner)
        XCTAssertEqual(strings.filter { $0.cents != nil }.count, 6, "the burst replaced the strum's result")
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

    // MARK: The second partial

    /// A low string whose own pitch is missing is read from its second partial, unless that partial is another string's pitch: Drop D's low D
    /// has the D string an octave above it, so a lone D3 must not make the low D read as sounding.
    func testALoneNoteOnAnotherStringsPitchDoesNotReadAsTheOctaveBelow() throws {
        let dropD = Tuning.named("guitar.dropD")!
        let rate = 48_000.0
        let d3 = dropD.frequency(ofString: 2, a4: 440)
        let samples = (0..<Int(rate)).map { Float(0.1 * sin(2 * .pi * d3 * Double($0) / rate)) }
        let strings = StrumAnalyzer.analyze(samples, sampleRate: rate, strings: (0..<6).map { dropD.frequency(ofString: $0, a4: 440) })
        XCTAssertNil(strings[0].cents, "the low D was not played")
        XCTAssertEqual(try XCTUnwrap(strings[2].cents), 0, accuracy: 3, "the D string was")
    }

    func testLeavingTheTunerClosesTheStrumCheck() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        tuner.openStrum()
        XCTAssertTrue(tuner.strum.isOpen)
        tuner.stop()
        XCTAssertFalse(tuner.strum.isOpen, "the next visit starts on Auto")
    }
}
