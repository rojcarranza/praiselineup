// the pitch detector (every string within 2 cents)

import AVFoundation
import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (captain's plan PRE-9, piece 4 done-when): "the tuner names test notes within 2 cents".
/// The detector hears synthesised guitar notes, with a touch of second harmonic, at both common sample rates.
final class PitchDetectorTests: XCTestCase {
    private let notes: [(name: String, hz: Double)] = [
        ("E2", 82.4069), ("A2", 110), ("D3", 146.832), ("G3", 195.998), ("B3", 246.942), ("E4", 329.628), ("A4", 440), ("E5", 659.255),
    ]

    private func tone(_ hz: Double, rate: Double, amplitude: Float = 0.3, count: Int = PitchDetector.windowSize) -> [Float] {
        (0..<count).map { i in
            let t = Double(i) / rate
            return amplitude * Float(sin(2 * .pi * hz * t) + 0.35 * sin(4 * .pi * hz * t + 0.4) + 0.1 * sin(6 * .pi * hz * t))
        }
    }

    private func cents(_ measured: Double, from hz: Double) -> Double { 1200 * log2(measured / hz) }

    func testNamesEachStringWithinTwoCentsAtBothSampleRates() throws {
        for rate in [44_100.0, 48_000.0] {
            let detector = PitchDetector(sampleRate: rate)
            for note in notes {
                let measured = try XCTUnwrap(detector.frequency(in: tone(note.hz, rate: rate)), "\(note.name) at \(rate) Hz heard nothing")
                XCTAssertLessThanOrEqual(abs(cents(measured, from: note.hz)), 2, "\(note.name) at \(rate) Hz read \(measured)")
            }
        }
    }

    func testDetunedStringReadsItsOffsetWithinTwoCents() throws {
        let detector = PitchDetector(sampleRate: 48_000)
        for offset in [-30.0, -7, 7, 30] {
            let hz = 440 * pow(2, offset / 1200)
            let reading = try XCTUnwrap(detector.reading(in: tone(hz, rate: 48_000)))
            XCTAssertEqual(reading.noteName, "A")
            XCTAssertEqual(reading.cents, offset, accuracy: 2, "A4 \(offset) cents off")
            XCTAssertEqual(reading.isInTune, abs(offset) < PitchReading.inTuneCents)
        }
    }

    func testSilenceAndNoiseGiveNoReading() {
        let detector = PitchDetector(sampleRate: 44_100)
        XCTAssertNil(detector.frequency(in: [Float](repeating: 0, count: PitchDetector.windowSize)), "silence")
        var seed: UInt32 = 7
        let noise = (0..<PitchDetector.windowSize).map { _ -> Float in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed) / Float(UInt32.max) - 0.5
        }
        XCTAssertNil(detector.frequency(in: noise), "white noise has no period")
    }

    /// A hum under the search range: its period is longer than the longest lag searched, so the dip is still falling at the edge and is not a period.
    /// Before the fix the edge lag read as 55 Hz, 700 cents under the low E.
    func testHumUnderTheSearchRangeGivesNoReading() {
        let range = Tuning.guitarStandard.searchRange(a4: 440)
        for rate in [44_100.0, 48_000.0] {
            let detector = PitchDetector(sampleRate: rate, range: range)
            for hz in [50.0, 52, 54] {
                let hum = (0..<PitchDetector.windowSize).map { Float(0.1 * sin(2 * .pi * hz * Double($0) / rate)) }
                XCTAssertNil(detector.frequency(in: hum), "\(hz) Hz hum at \(rate) Hz")
            }
        }
    }

    func testReadingNamesNotesInTheDesignSpellingAndNearestString() {
        let flat = PitchReading(frequency: 311.127)
        XCTAssertEqual(flat.noteName, "E♭")
        XCTAssertEqual(flat.octave, 4)
        let low = PitchReading(frequency: 82.4)
        XCTAssertEqual(low.noteName, "E")
        XCTAssertEqual(low.octave, 2)
        XCTAssertEqual(low.nearestString, 0)
        XCTAssertEqual(PitchReading(frequency: 250).nearestString, 4, "a sharp B3 is nearest the B string")
        XCTAssertEqual(PitchReading(frequency: 340).nearestString, 5, "a sharp E4 is nearest the high E")
        XCTAssertEqual(PitchReading(frequency: 440).cents, 0, accuracy: 0.001)
    }

    /// The windows the tap gathers: whatever buffer sizes arrive, each window is exactly 2,048 samples in order.
    func testAccumulatorHandsOutWholeWindowsInOrder() {
        let acc = WindowAccumulator()
        let ramp = (0..<5_000).map(Float.init)
        ramp.withUnsafeBufferPointer { p in
            acc.append(p.baseAddress!, count: 1_000)
            XCTAssertNil(acc.next())
            acc.append(p.baseAddress! + 1_000, count: 4_000)
        }
        let first = acc.next()
        let second = acc.next()
        XCTAssertEqual(first?.first, 0)
        XCTAssertEqual(first?.last, 2_047)
        XCTAssertEqual(second?.first, 2_048)
        XCTAssertEqual(second?.last, 4_095)
        XCTAssertNil(acc.next(), "904 samples wait for the next buffer")
    }

    /// The tuner reads a window every 512 samples: with a hop, each window is the 2,048 samples ending 512 later than the one before.
    func testAccumulatorWithAHopOverlapsItsWindows() {
        let acc = WindowAccumulator(size: 2_048, hop: 512)
        let ramp = (0..<3_000).map(Float.init)
        ramp.withUnsafeBufferPointer { acc.append($0.baseAddress!, count: 3_000) }
        let first = acc.next()
        let second = acc.next()
        XCTAssertEqual(first?.first, 0)
        XCTAssertEqual(first?.last, 2_047)
        XCTAssertEqual(second?.first, 512)
        XCTAssertEqual(second?.last, 2_559)
        XCTAssertNil(acc.next(), "the third window needs samples up to 3,071")
    }
}
