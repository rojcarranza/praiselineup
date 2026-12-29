import AVFoundation
import XCTest

@testable import PracticeAudio

/// Intent (PLS-104, the captain's "I can't see ... if it's up or down"): the Tuner measures against the string being
/// tuned and says which way to turn the peg; in tune needs a half-second hold and ends only past the window plus 2 cents.
@MainActor
final class TunerTests: XCTestCase {
    private func hz(_ string: Int, cents: Double) -> Double { StringReading.frequencies[string] * pow(2, cents / 1_200) }

    /// A low E 70 cents flat (79.14 Hz) used to read "E♭, 30 cents sharp" and tell you to loosen.
    func testLowEFlatBySeventyCentsReadsTighten() {
        let reading = StringReading(frequency: hz(0, cents: -70))
        XCTAssertEqual(reading.string, 0)
        XCTAssertEqual(reading.cents, -70, accuracy: 0.01)
        XCTAssertEqual(reading.instruction, "Tighten")
        XCTAssertEqual(reading.centsText, "70 cents flat")
    }

    func testSharpStringSaysLoosen() {
        let reading = StringReading(frequency: hz(4, cents: 25))
        XCTAssertEqual(reading.string, 4)
        XCTAssertEqual(reading.instruction, "Loosen")
    }

    func testLockedStringMeasuresAgainstItNotTheNearest() {
        let reading = StringReading(frequency: hz(1, cents: 10), lockedTo: 0)
        XCTAssertEqual(reading.string, 0)
        XCTAssertGreaterThan(reading.cents, 500, "an A is far sharp of the low E it is locked to")
    }

    func testInTuneNeedsHalfASecondInsideTheWindow() {
        var hold = InTuneHold()
        let t0 = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(hold.update(cents: 1, at: t0))
        XCTAssertFalse(hold.update(cents: 1, at: t0.addingTimeInterval(0.4)))
        XCTAssertTrue(hold.update(cents: 1, at: t0.addingTimeInterval(0.5)))
    }

    func testLeavingTheWindowRestartsTheHold() {
        var hold = InTuneHold()
        let t0 = Date(timeIntervalSince1970: 1_000)
        hold.update(cents: 1, at: t0)
        hold.update(cents: 5, at: t0.addingTimeInterval(0.3))
        XCTAssertFalse(hold.update(cents: 1, at: t0.addingTimeInterval(0.6)), "the clock restarted at 0.6")
        XCTAssertTrue(hold.update(cents: 1, at: t0.addingTimeInterval(1.1)))
    }

    func testInTuneEndsOnlyPastTheWindowPlusTwoCents() {
        var hold = InTuneHold()
        let t0 = Date(timeIntervalSince1970: 1_000)
        hold.update(cents: 0, at: t0)
        hold.update(cents: 0, at: t0.addingTimeInterval(0.6))
        XCTAssertTrue(hold.isInTune)
        XCTAssertTrue(hold.update(cents: 6, at: t0.addingTimeInterval(0.7)), "6 cents is the edge, still in tune")
        XCTAssertTrue(hold.update(cents: -5.5, at: t0.addingTimeInterval(0.8)))
        XCTAssertFalse(hold.update(cents: 6.5, at: t0.addingTimeInterval(0.9)))
    }

    /// Readings arrive from the microphone as PitchReading; the Tuner steadies them.
    func testTunerSteadiesTheReadingAndCountsTheStringInTuneOnce() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let t0 = Date(timeIntervalSince1970: 1_000)
        for i in 0..<12 {
            let wobble = i % 2 == 0 ? 1.5 : -1.5
            tuner.ingest(PitchReading(frequency: hz(2, cents: wobble)), at: t0.addingTimeInterval(Double(i) * 0.1))
        }
        XCTAssertEqual(tuner.target?.string, 2)
        XCTAssertTrue(tuner.isInTune)
        XCTAssertEqual(tuner.inTuneCount, 1)
    }

    /// After a finish the tuner starts to listen for all strings while the finished one still rings. Taken for a pluck, that ring could pass for the next
    /// string, which "a new pluck at the next strings own pitch" is.
    func testAStringStillRingingWhenTheTunerListensForAllAgainIsNoPluck() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        tuner.lock(to: 1)
        func ring(_ windows: Range<Int>, pluckedAt pluck: Int) {
            for i in windows {
                tuner.ingest(Heard(frequency: hz(1, cents: 1), level: 0.02, fresh: i == pluck ? 0.06 : 0.02, floor: 0.001, at: Double(i) * 0.01))
            }
        }
        tuner.ingest(Heard(frequency: nil, level: 0.0002, fresh: 0.0002, floor: 0.001, at: -0.01))
        ring(0..<70, pluckedAt: 0)
        XCTAssertEqual(tuner.plucks, 1)
        tuner.useAuto()
        ring(70..<140, pluckedAt: -1)
        XCTAssertEqual(tuner.target?.string, 1)
        XCTAssertEqual(tuner.plucks, 1, "it only rings on")
        ring(140..<180, pluckedAt: 140)
        XCTAssertEqual(tuner.plucks, 2)
    }

    /// Tech spec 8: VoiceOver's line changes at most once a second, so it is read to its end. The string goes from 40 cents flat to in tune in 4 s.
    func testTheReadingVoiceOverSpeaksChangesAtMostOnceASecond() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        var changes: [Double] = []
        for i in 0..<400 {
            let at = Double(i) * 0.01
            let before = tuner.spoken
            tuner.ingest(Heard(frequency: hz(1, cents: -40 + at * 10), level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: at))
            if tuner.spoken != before { changes.append(at) }
        }
        XCTAssertEqual(changes.count, 4, "\(changes)")
        XCTAssertTrue(zip(changes, changes.dropFirst()).allSatisfy { $1 - $0 > 0.99 }, "\(changes)")
    }

    func testOneStrayWindowDoesNotMoveTheMiddleOfFive() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let t0 = Date(timeIntervalSince1970: 1_000)
        for i in 0..<8 { tuner.ingest(PitchReading(frequency: hz(1, cents: -20)), at: t0.addingTimeInterval(Double(i) * 0.05)) }
        tuner.ingest(PitchReading(frequency: hz(1, cents: 30)), at: t0.addingTimeInterval(0.45))
        XCTAssertEqual(tuner.target?.cents ?? 0, -20, accuracy: 0.5)
    }

    /// A string 3 cents off read clearly for a fifth of a second, then dying through the band where no reading is taken: its last number is one
    /// measurement, and half a second of it must not make the string in tune.
    func testWindowsThatTakeNoReadingDoNotHoldTheLastNumberInTune() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -3)
        for i in 0..<20 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.cents ?? 0, -3, accuracy: 0.5)
        for i in 20..<90 { tuner.ingest(Heard(frequency: a, level: 0.0015, fresh: 0.0015, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.string, 1, "the number is still shown")
        XCTAssertFalse(tuner.isInTune)
        XCTAssertEqual(tuner.inTuneCount, 0)
    }

    /// The time a string spends where no reading is taken does not count toward in tune: a string 2 cents off read for 0.3 s, then 2 s through the
    /// band under the clear line, is not in tune on its next clear reading, only half a second of readings later.
    func testTimeWithNoReadingDoesNotCountTowardInTune() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -2)
        for i in 0..<30 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertFalse(tuner.isInTune)
        for i in 30..<230 { tuner.ingest(Heard(frequency: a, level: 0.0015, fresh: 0.0015, floor: 0.001, at: Double(i) * 0.01)) }
        for i in 230..<240 { tuner.ingest(Heard(frequency: a, level: 0.003, fresh: 0.003, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertFalse(tuner.isInTune, "a tenth of a second of readings after the gap")
        for i in 240..<300 { tuner.ingest(Heard(frequency: a, level: 0.003, fresh: 0.003, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isInTune)
    }

    /// A string damped and plucked again: the readings before the silence do not make the new pluck in tune on its first readings.
    func testAStringPluckedAgainAfterSilenceStartsItsHalfSecondAgain() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -2)
        for i in 0..<30 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        for i in 30..<230 { tuner.ingest(Heard(frequency: nil, level: 0.0002, fresh: 0.0002, floor: 0.001, at: Double(i) * 0.01)) }
        for i in 230..<250 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 230 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.string, 1)
        XCTAssertFalse(tuner.isInTune, "the new pluck's first readings")
        XCTAssertEqual(tuner.inTuneCount, 0)
        for i in 250..<310 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isInTune)
    }

    /// The low E in tune, then a G 20 cents flat that the detector reads only at 3 times its pitch: the G's number is worked out from the settled
    /// readings and kept, never measured, so the low E's in tune must not carry over to it.
    func testInTuneDoesNotCarryOverToTheNextStringWhoseWindowsKeepItsNumber() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let lowE = hz(0, cents: 1)
        for i in 0..<70 { tuner.ingest(Heard(frequency: lowE, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isInTune)
        let flatG = hz(3, cents: -20) * 3
        for i in 70..<130 { tuner.ingest(Heard(frequency: flatG, level: 0.02, fresh: i == 70 ? 0.06 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.string, 3)
        XCTAssertEqual(tuner.target?.cents ?? 0, -20, accuracy: 0.5)
        XCTAssertEqual(tuner.target?.instruction, "Tighten")
        XCTAssertFalse(tuner.isInTune)
        XCTAssertEqual(tuner.inTuneCount, 1)
    }

    /// Issue #412: the engine calls the microphone tap on an audio thread of its own, and the tap the Tuner put on the microphone
    /// stopped the app at its first buffer, because it was made on the main actor. Here the Tuner puts its tap on an engine that
    /// renders a synthesised A string (with two overtones, as in `PitchDetectorTests`) in place of the microphone, and the reading
    /// reaches the Tuner.
    func testTheTapRunsOnTheEnginesAudioThreadAndItsReadingReachesTheTuner() async throws {
        let rate = 48_000.0
        let count = 16 * PitchDetector.windowSize
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let aString = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
        aString.frameLength = AVAudioFrameCount(count)
        let a = StringReading.frequencies[1]
        for i in 0..<count {
            let t = Double(i) / rate
            aString.floatChannelData![0][i] = 0.3 * Float(sin(2 * .pi * a * t) + 0.35 * sin(4 * .pi * a * t + 0.4) + 0.1 * sin(6 * .pi * a * t))
        }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        let tuner = Tuner()
        tuner.markListeningForTests()
        try tuner.listen(to: player, format: format)
        try engine.start()
        defer { engine.stop() }
        player.scheduleBuffer(aString, at: nil, options: [], completionHandler: nil)
        player.play()
        let out = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096))
        for _ in 0..<(count / 4_096) { XCTAssertEqual(try engine.renderOffline(4_096, to: out), .success) }
        // The engine hands the tap its buffers on its own thread, and each reading reaches the Tuner in a main-actor task.
        for _ in 0..<200 where tuner.target == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(tuner.target?.string, 1, "the A string")
        XCTAssertEqual(tuner.target?.cents ?? 100, 0, accuracy: 2)
    }

    func testTappingAStringLocksUntilAuto() {
        let tuner = Tuner()
        tuner.lock(to: 3)
        XCTAssertEqual(tuner.lockedString, 3)
        tuner.useAuto()
        XCTAssertNil(tuner.lockedString)
    }

    /// A window still queued from a tap that was replaced (a new tuning or A4) carries the old listener's clock and must not reach the follower.
    func testAWindowFromAReplacedTapIsDropped() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = StringReading.frequencies[1]
        func windows(from tap: Int) {
            for i in 0..<10 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.011), fromTap: tap) }
        }
        windows(from: tuner.tapGeneration + 1)
        XCTAssertNil(tuner.target, "windows of another tap")
        windows(from: tuner.tapGeneration)
        XCTAssertEqual(tuner.target?.string, 1)
    }
}
