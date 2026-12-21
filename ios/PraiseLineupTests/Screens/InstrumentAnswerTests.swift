import XCTest

@testable import ChordDiagrams
@testable import PraiseLineup

/// Intent (PLS-435, the captain: Just me "don't ask if im guitar player, pianist or ukulele, drums etc"; PLS-600: Bass stays Bass): each answer on
/// "What do you play?" picks the matching My part tile, and so sets My part and the chord diagrams' instrument.
final class InstrumentAnswerTests: XCTestCase {
    private func settings() -> DisplaySettings { DisplaySettings(defaults: UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!) }

    func testEachAnswerSetsTheTwoExistingSettings() {
        let expected: [(InstrumentAnswer, PLPlays, PLPart, DiagramInstrument)] = [
            (.guitar, .guitar, .chords, .guitar), (.piano, .piano, .chords, .piano), (.ukulele, .ukulele, .chords, .ukulele),
            (.bass, .bass, .chords, .guitar), (.drums, .drums, .drums, .guitar), (.vocals, .vocals, .vocals, .guitar),
        ]
        XCTAssertEqual(InstrumentAnswer.allCases.count, expected.count)
        for (answer, plays, part, diagrams) in expected {
            let s = settings()
            answer.apply(to: s)
            XCTAssertEqual(s.plays, plays, "\(answer)")
            XCTAssertEqual(s.myPart, part, "\(answer)")
            XCTAssertEqual(s.diagramInstrument, diagrams, "\(answer)")
        }
    }

    func testAnswersWithoutDiagramsLeaveTheChosenInstrumentAlone() {
        let s = settings()
        s.diagramInstrument = .ukulele
        InstrumentAnswer.bass.apply(to: s)
        XCTAssertEqual(s.diagramInstrument, .ukulele)
    }
}
