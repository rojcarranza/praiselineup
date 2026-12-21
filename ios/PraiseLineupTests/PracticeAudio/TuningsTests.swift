// Also described together with `TunerFixtureTests`: see the comment at the top of `TunerFixtureTests.swift`.

import XCTest

@testable import PracticeAudio
@testable import PraiseLineup

/// Intent (PLS-844 plan, piece 1: "a catalog of tunings, with A4 as a setting"): the fixed list of tunings the plan names, their strings read against
/// the chosen A4, and a bass's low strings getting the longer window.
final class TuningsTests: XCTestCase {
    private func names(_ tuning: Tuning) -> [String] { (0..<tuning.stringCount).map { tuning.noteName(ofString: $0) + String(tuning.octave(ofString: $0)) } }

    func testTheCatalogHoldsThePlansTunings() {
        let list = Tuning.catalog.map { "\($0.instrument.rawValue) \($0.name)" }
        XCTAssertEqual(
            list,
            [
                "guitar Standard", "guitar Drop D", "guitar Half step down", "guitar Whole step down", "guitar DADGAD", "guitar Open D", "guitar Open G",
                "bass4 Standard", "bass4 Drop D", "bass4 Half step down", "bass5 Standard", "ukulele Standard (high G)", "ukulele Low G",
            ])
        XCTAssertEqual(Set(Tuning.catalog.map(\.id)).count, Tuning.catalog.count, "ids are unique")
    }

    func testStringsOfEachTuning() {
        XCTAssertEqual(names(.guitarStandard), ["E2", "A2", "D3", "G3", "B3", "E4"])
        XCTAssertEqual(names(Tuning.named("guitar.dropD")!), ["D2", "A2", "D3", "G3", "B3", "E4"])
        XCTAssertEqual(names(Tuning.named("guitar.dadgad")!), ["D2", "A2", "D3", "G3", "A3", "D4"])
        XCTAssertEqual(names(Tuning.named("guitar.openD")!), ["D2", "A2", "D3", "F♯3", "A3", "D4"])
        XCTAssertEqual(names(Tuning.named("guitar.openG")!), ["D2", "G2", "D3", "G3", "B3", "D4"])
        XCTAssertEqual(names(Tuning.named("guitar.halfDown")!), ["E♭2", "A♭2", "D♭3", "F♯3", "B♭3", "E♭4"])
        XCTAssertEqual(names(Tuning.named("guitar.wholeDown")!), ["D2", "G2", "C3", "F3", "A3", "D4"])
        XCTAssertEqual(names(Tuning.named("bass4.standard")!), ["E1", "A1", "D2", "G2"])
        XCTAssertEqual(names(Tuning.named("bass5.standard")!), ["B0", "E1", "A1", "D2", "G2"])
        XCTAssertEqual(names(Tuning.named("ukulele.standard")!), ["G4", "C4", "E4", "A4"], "re-entrant: the G is above the C")
        XCTAssertEqual(names(Tuning.named("ukulele.lowG")!), ["G3", "C4", "E4", "A4"])
    }

    func testEachInstrumentsFirstTuningIsItsStandard() {
        for instrument in TunerInstrument.allCases where instrument != .chromatic {
            XCTAssertEqual(Tuning.standard(for: instrument).id, "\(instrument.rawValue).standard")
        }
    }

    func testReferencePitchMovesEveryString() {
        XCTAssertEqual(Tuning.guitarStandard.frequency(ofString: 1, a4: 440), 110, accuracy: 0.001)
        XCTAssertEqual(Tuning.guitarStandard.frequency(ofString: 1, a4: 432), 108, accuracy: 0.001)
        // A string at 108 Hz is in tune at A = 432 and 31.8 cents flat at A = 440.
        XCTAssertEqual(StringReading(frequency: 108, tuning: .guitarStandard, a4: 432).cents, 0, accuracy: 0.01)
        XCTAssertEqual(StringReading(frequency: 108, tuning: .guitarStandard, a4: 440).cents, -31.77, accuracy: 0.01)
    }

    func testReferencePitchStaysBetween430And450AndIsKept() throws {
        XCTAssertEqual(TunerReference.clamped(420), 430)
        XCTAssertEqual(TunerReference.clamped(461), 450)
        XCTAssertEqual(TunerReference.clamped(442.4), 442)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TuningsTests-\(UUID().uuidString)"))
        XCTAssertEqual(TunerReference.stored(in: defaults), 440, "nothing kept yet")
        TunerReference.store(443, in: defaults)
        XCTAssertEqual(TunerReference.stored(in: defaults), 443)
    }

    func testAutoNamesTheStringOfTheChosenTuning() {
        let dropD = Tuning.named("guitar.dropD")!
        let reading = StringReading(frequency: dropD.frequency(ofString: 0, a4: 440) * pow(2, -20 / 1_200), tuning: dropD)
        XCTAssertEqual(reading.name, "D")
        XCTAssertEqual(reading.octave, 2)
        XCTAssertEqual(reading.centsText, "20 cents flat")
    }

    func testOnlyABassesLowStringsNeedTheLongWindow() {
        XCTAssertEqual(Tuning.guitarStandard.windowSize, 2_048)
        XCTAssertEqual(Tuning.named("ukulele.lowG")!.windowSize, 2_048)
        XCTAssertEqual(Tuning.named("bass4.standard")!.windowSize, 4_096)
        XCTAssertEqual(Tuning.named("bass5.standard")!.windowSize, 4_096)
    }

    func testSearchRangeStopsAFifthOutsideTheStrings() {
        let range = Tuning.guitarStandard.searchRange(a4: 440)
        XCTAssertEqual(range.lowerBound, 82.407 / 1.5, accuracy: 0.01)
        XCTAssertEqual(range.upperBound, 329.628 * 1.5, accuracy: 0.01)
    }
}
