import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-844 piece 2, the captain's "the measurement disappears faster and the numbers can't read properly"): the last reading stays through
/// silence until the next pluck, a tapped string or leaving the page; its number is in whole cents and changes at most 6 times a second; the trail
/// holds the last 4 seconds.
@MainActor
final class TunerDisplayTests: XCTestCase {
    private func hz(_ string: Int, cents: Double) -> Double { StringReading.frequencies[string] * pow(2, cents / 1_200) }

    /// 23 windows a second for 3 s of an A string drifting from 30 cents sharp to 10 flat: the number is whole and changes at most 6 times in any second.
    func testNumberChangesAtMostSixTimesASecondInWholeCents() {
        var display = TunerDisplay()
        var changes: [TimeInterval] = []
        var last: Int?
        for i in 0..<69 {
            let t = Double(i) / 23
            display.measure(cents: 30 - 40 * t / 3 + (i % 2 == 0 ? 0.4 : -0.4), at: t)
            if display.cents != last {
                changes.append(t)
                last = display.cents
            }
        }
        XCTAssertGreaterThan(changes.count, 6, "the number follows the string")
        for start in changes { XCTAssertLessThanOrEqual(changes.filter { $0 >= start && $0 < start + 1 }.count, 6) }
    }

    func testNumberShowsTheFirstMeasurementAtOnceAndRoundsToWholeCents() {
        var display = TunerDisplay()
        display.measure(cents: -7.6, at: 10)
        XCTAssertEqual(display.cents, -8)
        XCTAssertEqual(TunerDisplay.text(-8), "-8")
        XCTAssertEqual(TunerDisplay.text(12), "+12")
        XCTAssertEqual(TunerDisplay.text(0), "0")
    }

    /// A new value 0.04 s after a change waits for its sixth of a second, and is shown by a later window that measured nothing: a note that ends
    /// right after a change must not hold the older number beside the words of the last reading.
    func testAWaitingValueIsShownByTheNextWindowEvenWhenItMeasuresNothing() {
        var display = TunerDisplay()
        display.measure(cents: -9, at: 0)
        display.measure(cents: -8, at: 0.04)
        XCTAssertEqual(display.cents, -9, "waits")
        display.advance(at: 0.1)
        XCTAssertEqual(display.cents, -9)
        display.advance(at: 0.2)
        XCTAssertEqual(display.cents, -8)
    }

    func testTrailKeepsOnlyTheLastFourSeconds() {
        var display = TunerDisplay()
        for i in 0..<120 { display.measure(cents: 5, at: Double(i) * 0.05) }
        XCTAssertEqual(display.trail.first!.at, 5.95 - 4, accuracy: 0.001)
        XCTAssertEqual(display.trail.last!.at, 5.95, accuracy: 0.001)
    }

    /// An A 8 cents flat read for half a second, then silence: the number, the trail and the target stay and the note reads as held for a while, then
    /// the captain's "also clear any number after quiet" takes them all away, and the next note shows again.
    func testTheLastReadingStaysThroughShortSilenceThenClearsAfterQuiet() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -8)
        for i in 0..<60 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.display.cents, -8)
        XCTAssertFalse(tuner.isHeld)
        let trail = tuner.display.trail
        for i in 60..<560 { tuner.ingest(Heard(frequency: nil, level: 0.0002, fresh: 0.0002, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isHeld)
        XCTAssertEqual(tuner.display.cents, -8)
        XCTAssertEqual(tuner.display.trail, trail, "five seconds of silence take nothing from the trail")
        XCTAssertEqual(tuner.target?.string, 1)
        for i in 560..<1_200 { tuner.ingest(Heard(frequency: nil, level: 0.0002, fresh: 0.0002, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertNil(tuner.display.cents, "after a stretch of quiet the number goes")
        XCTAssertTrue(tuner.display.trail.isEmpty)
        XCTAssertNil(tuner.target)
        XCTAssertNil(tuner.reading)
        XCTAssertFalse(tuner.isHeld)
        tuner.ingest(Heard(frequency: a, level: 0.02, fresh: 0.05, floor: 0.001, at: 13))
        for i in 1..<60 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: 0.02, floor: 0.001, at: 13 + Double(i) * 0.01)) }
        XCTAssertEqual(tuner.display.cents, -8, "the next pluck reads as before")
    }

    /// The string's last windows swell above the room floor with no pluck and no reading of its own pitch: the reading stays the last reading.
    func testWindowsAboveTheFloorWithoutAPluckDoNotEndTheLastReading() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -8)
        for i in 0..<60 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        for i in 60..<100 { tuner.ingest(Heard(frequency: nil, level: 0.0009, fresh: 0.0009, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isHeld)
        for i in 100..<140 { tuner.ingest(Heard(frequency: nil, level: 0.0012, fresh: 0.0012, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertTrue(tuner.isHeld, "sound above the floor is not a pluck")
        XCTAssertEqual(tuner.display.cents, -8)
    }

    func testATappedStringAndLeavingClearTheNumberAndTheTrail() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        let a = hz(1, cents: -8)
        for i in 0..<60 { tuner.ingest(Heard(frequency: a, level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertNotNil(tuner.display.cents)
        tuner.lock(to: 3)
        XCTAssertNil(tuner.display.cents)
        XCTAssertTrue(tuner.display.trail.isEmpty)
        for i in 0..<60 { tuner.ingest(Heard(frequency: hz(3, cents: 5), level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.display.cents, 5)
        tuner.stop()
        XCTAssertNil(tuner.display.cents)
    }

    /// Another string plucked: its number starts from its own first measurement, not the old string's trail.
    func testANewStringStartsItsOwnNumberAndTrail() {
        let tuner = Tuner()
        tuner.markListeningForTests()
        for i in 0..<60 { tuner.ingest(Heard(frequency: hz(1, cents: -8), level: 0.02, fresh: i == 0 ? 0.05 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        for i in 60..<130 { tuner.ingest(Heard(frequency: hz(2, cents: 14), level: 0.02, fresh: i == 60 ? 0.06 : 0.02, floor: 0.001, at: Double(i) * 0.01)) }
        XCTAssertEqual(tuner.target?.string, 2)
        XCTAssertEqual(tuner.display.cents, 14)
        XCTAssertTrue(tuner.display.trail.allSatisfy { abs($0.cents - 14) < 2 })
    }
}
