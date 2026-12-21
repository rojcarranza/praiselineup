import XCTest

@testable import ChordDiagrams
@testable import PraiseLineup

/// Intent (PLS-583, the captain: "guitar, drummers, Vocals, SongLeader etc", and "most [song leaders] hold instruments ... guitar or keys"):
/// My part is seven tiles, each opening one of the three screens; a choice saved before the tiles carries over without any song screen changing.
final class MyPartTests: XCTestCase {
    private func suite() -> UserDefaults { UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")! }

    func testEveryTileOpensItsScreenAndSetsItsDiagrams() {
        let expected: [(PLPlays, PLPart, DiagramInstrument?)] = [
            (.guitar, .chords, .guitar), (.piano, .chords, .piano), (.ukulele, .chords, .ukulele), (.bass, .chords, nil),
            (.drums, .drums, nil), (.vocals, .vocals, nil),
        ]
        XCTAssertEqual(PLPlays.allCases.count, expected.count + 1)
        for (plays, part, diagrams) in expected {
            let s = DisplaySettings(defaults: suite())
            s.diagramInstrument = .ukulele
            s.choose(plays)
            XCTAssertEqual(s.myPart, part, "\(plays)")
            XCTAssertEqual(s.diagramInstrument, diagrams ?? .ukulele, "\(plays)")
            XCTAssertEqual(s.plays, plays, "\(plays)")
        }
    }

    func testASongLeaderOpensTheScreenOfWhatTheyHold() {
        let expected: [(PLLeaderHolds, PLPart, DiagramInstrument)] = [
            (.guitar, .chords, .guitar), (.keys, .chords, .piano), (.drums, .drums, .ukulele), (.voice, .vocals, .ukulele),
        ]
        for (holds, part, diagrams) in expected {
            let s = DisplaySettings(defaults: suite())
            s.diagramInstrument = .ukulele
            s.choose(.songLeader, holds: holds)
            XCTAssertEqual(s.plays, .songLeader, "\(holds)")
            XCTAssertEqual(s.myPart, part, "\(holds)")
            XCTAssertEqual(s.diagramInstrument, diagrams, "\(holds)")
        }
    }

    /// Each value saved before the tiles: Chords is Guitar, or Piano or keys, or Ukulele by the saved diagrams; Drums and Vocals stay.
    func testASavedChoiceCarriesOverAndChangesNothingElse() {
        let saved: [(String, String, PLPlays, PLPart)] = [
            ("Chords", "Guitar", .guitar, .chords), ("Chords", "Piano", .piano, .chords), ("Chords", "Ukulele", .ukulele, .chords),
            ("Drums", "Piano", .drums, .drums), ("Vocals", "Ukulele", .vocals, .vocals),
        ]
        for (part, diagrams, plays, screen) in saved {
            let d = suite()
            d.set(part, forKey: "myPart")
            d.set(diagrams, forKey: "diagramInstrument")
            let s = DisplaySettings(defaults: d)
            XCTAssertEqual(s.plays, plays, "\(part) + \(diagrams)")
            XCTAssertEqual(s.myPart, screen, "\(part) + \(diagrams)")
            XCTAssertEqual(s.diagramInstrument.rawValue, diagrams, "\(part) + \(diagrams)")
        }
        XCTAssertEqual(DisplaySettings(defaults: suite()).plays, .guitar, "nothing saved is Guitar, as Chords was")
    }

    func testTheTilePickedSurvivesARelaunchUnlessMyPartIsSetAnotherWay() {
        let d = suite()
        let first = DisplaySettings(defaults: d)
        first.choose(.bass)
        XCTAssertEqual(DisplaySettings(defaults: d).plays, .bass, "Bass stays Bass")
        d.set("Drums", forKey: "myPart")
        XCTAssertEqual(DisplaySettings(defaults: d).plays, .drums, "a launch argument's My part wins over a tile for another screen")
        first.choose(.songLeader, holds: .voice)
        XCTAssertEqual(DisplaySettings(defaults: d).leaderHolds, .voice)
    }

    func testTheChordSheetsChoiceHoldsUntilThePartChangesAgain() {
        let s = DisplaySettings(defaults: suite())
        s.choose(.guitar)
        s.diagramInstrument = .piano
        XCTAssertEqual(s.plays, .guitar)
        XCTAssertEqual(s.diagramInstrument, .piano)
        s.choose(.ukulele)
        XCTAssertEqual(s.diagramInstrument, .ukulele)
    }

    func testSongLeaderIsListedInChurchGroupsOrOnceChosen() {
        XCTAssertFalse(PLPlays.listed(inChurch: false, current: .guitar).contains(.songLeader))
        XCTAssertEqual(PLPlays.listed(inChurch: true, current: .guitar).last, .songLeader)
        XCTAssertTrue(PLPlays.listed(inChurch: false, current: .songLeader).contains(.songLeader))
        XCTAssertEqual(
            PLPlays.listed(inChurch: true, current: .guitar).map(\.rawValue), ["Guitar", "Piano or keys", "Ukulele", "Bass", "Drums", "Vocals", "Song leader"])
    }
}
