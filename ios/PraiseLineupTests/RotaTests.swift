import XCTest

@testable import PraiseLineup

/// Intent (PLS-492 change 23, answer badge_count with-a-part): a date's badge and its role rows count the same people. The rota gives
/// each person one standing, and the badges count only people with a part, a can't make it notice before away.
final class RotaTests: XCTestCase {
    private let parts: [String: PersonKey] = ["Keys": "Daniel Bakker", "Drums": "Ruth Jansen", "Bass": "Sam Drums"]

    func testEachPersonStandsInOneWay() {
        let rota = Rota(assignments: parts, cantMake: ["Daniel Bakker", "Ruth Jansen", "Maya Keys"], away: ["Ruth Jansen", "Sam Drums", "Joel Mans"])
        XCTAssertEqual(rota.standing(of: "Daniel Bakker"), .playingCantMake)
        XCTAssertEqual(rota.standing(of: "Ruth Jansen"), .playingCantMake, "a notice takes precedence over away")
        XCTAssertEqual(rota.standing(of: "Sam Drums"), .playingAway)
        XCTAssertEqual(rota.standing(of: "Maya Keys"), .cantMake, "on the team with no part")
        XCTAssertEqual(rota.standing(of: "Joel Mans"), .away)
        XCTAssertEqual(rota.standing(of: "Anna Probe"), .free)
        XCTAssertEqual(Rota(assignments: parts, cantMake: [], away: []).standing(of: "Daniel Bakker"), .playing)
    }

    /// The badge said 2 while one row was marked: the second person had no part.
    func testTheBadgeCountsOnlyPeopleWithAPartAsTheRowsDo() {
        let rota = Rota(assignments: parts, cantMake: ["Daniel Bakker", "Maya Keys"], away: ["Sam Drums", "Joel Mans", "Daniel Bakker"])
        XCTAssertEqual(rota.cantMakeWithPart, ["Daniel Bakker"])
        XCTAssertEqual(rota.awayWithPart, ["Sam Drums"], "counted once: Daniel is already in the notices, Joel has no part")
        let marked = parts.keys.filter { rota.standing(ofPart: $0).cannotCome }
        XCTAssertEqual(marked.count, rota.cantMakeWithPart.count + rota.awayWithPart.count, "the rows mark the people the badges count")
    }

    func testAnEmptyPartIsFree() {
        XCTAssertEqual(Rota(assignments: parts, cantMake: [], away: []).standing(ofPart: "Guitar"), .free)
    }
}
