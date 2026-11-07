import XCTest
@testable import PraiseEverywhere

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
        hold.update(cents: 0, at: t0); hold.update(cents: 0, at: t0.addingTimeInterval(0.6))
        XCTAssertTrue(hold.isInTune)
        XCTAssertTrue(hold.update(cents: 6, at: t0.addingTimeInterval(0.7)), "6 cents is the edge, still in tune")
        XCTAssertTrue(hold.update(cents: -5.5, at: t0.addingTimeInterval(0.8)))
        XCTAssertFalse(hold.update(cents: 6.5, at: t0.addingTimeInterval(0.9)))
    }

    /// Readings arrive from the microphone as PitchReading; the Tuner steadies them and tracks check marks.
    func testTunerSteadiesTheReadingAndMarksTheStringTuned() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let t0 = Date(timeIntervalSince1970: 1_000)
        for i in 0..<12 {
            let wobble = i % 2 == 0 ? 1.5 : -1.5
            tuner.ingest(PitchReading(frequency: hz(2, cents: wobble)), at: t0.addingTimeInterval(Double(i) * 0.1))
        }
        XCTAssertEqual(tuner.target?.string, 2)
        XCTAssertTrue(tuner.isInTune)
        XCTAssertEqual(tuner.tuned, [2])
        XCTAssertEqual(tuner.inTuneCount, 1)
    }

    func testOneStrayWindowDoesNotMoveTheMiddleOfFive() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let t0 = Date(timeIntervalSince1970: 1_000)
        for i in 0..<4 { tuner.ingest(PitchReading(frequency: hz(1, cents: -20)), at: t0.addingTimeInterval(Double(i) * 0.05)) }
        tuner.ingest(PitchReading(frequency: hz(1, cents: 30)), at: t0.addingTimeInterval(0.25))
        XCTAssertEqual(tuner.target?.cents ?? 0, -20, accuracy: 0.5)
    }

    func testTappingAStringLocksUntilAuto() {
        let tuner = Tuner()
        tuner.lock(to: 3)
        XCTAssertEqual(tuner.lockedString, 3)
        tuner.useAuto()
        XCTAssertNil(tuner.lockedString)
    }
}
