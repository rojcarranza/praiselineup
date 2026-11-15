import XCTest
@testable import PraiseLineup

/// Intent (PLS-435, the captain: Just me "don't ask if im guitar player, pianist or ukulele, drums etc"): each answer on "What do you play?"
/// sets My part and the chord diagrams' instrument as the accepted plan says, and stores no new value.
final class InstrumentAnswerTests: XCTestCase {
    private func settings() -> DisplaySettings { DisplaySettings(defaults: UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!) }

    func testEachAnswerSetsTheTwoExistingSettings() {
        let expected: [(InstrumentAnswer, PLPart, DiagramInstrument)] = [
            (.guitar, .chords, .guitar), (.piano, .chords, .piano), (.ukulele, .chords, .ukulele),
            (.bass, .chords, .guitar), (.drums, .drums, .guitar), (.vocals, .vocals, .guitar),
        ]
        XCTAssertEqual(InstrumentAnswer.allCases.count, expected.count)
        for (answer, part, diagrams) in expected {
            let s = settings()
            answer.apply(to: s)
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
