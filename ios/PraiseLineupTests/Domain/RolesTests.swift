// and roles (the intent of adding custom roles not in the default list, adding from the assign sheet, up to twenty
// roles per group, icon guessing from the name with a neutral fallback, a member sees them read-only, persistence for
// a group with no signed-in church). people without the app (named on the Schedule and This Sunday from the server's
// answer, offered beside the members, sent as a person and never as a member, not counted as teammates, and taken off
// a date by a removal only until that date starts, as the server does)

import XCTest

@testable import PraiseLineup

/// Intent (PLS-85 piece 1, the captain's ask): a group can add a role the default list lacks, such as Devotion, that shows on every date;
/// a role's icon is guessed from its name with a neutral fallback; a group holds up to twenty roles.
@MainActor
final class RolesTests: XCTestCase {
    private func makeStore() -> ChurchStore {
        ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pl-roles-\(UUID().uuidString)"))
    }

    func testAddedRoleShowsOnEveryDateAndUnassigned() {
        let store = makeStore()
        XCTAssertTrue(store.addRole("  Devotion "))
        XCTAssertEqual(store.parts.last, "Devotion")
        XCTAssertTrue(store.services.allSatisfy { $0.member(for: "Devotion") == nil }, "unassigned until filled")
        XCTAssertEqual(store.parts.count, ServiceRole.allCases.count + 1)
    }

    func testAddedRoleSurvivesARelaunch() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-roles-\(UUID().uuidString)")
        XCTAssertTrue(ChurchStore(directory: dir).addRole("Devotion"))
        XCTAssertEqual(ChurchStore(directory: dir).parts.last, "Devotion")
    }

    func testDuplicateAndEmptyRolesAreRefused() {
        let store = makeStore()
        XCTAssertFalse(store.addRole("keys"))
        XCTAssertFalse(store.addRole("   "))
        XCTAssertEqual(store.parts.count, ServiceRole.allCases.count)
    }

    func testTheListStopsAtTwenty() {
        let store = makeStore()
        for n in store.parts.count..<20 { XCTAssertTrue(store.addRole("Role \(n)")) }
        XCTAssertEqual(store.parts.count, 20)
        XCTAssertFalse(store.addRole("One too many"))
    }

    func testIconsAreGuessedFromTheName() {
        XCTAssertEqual(ServiceRole.icon(forPart: "Devotion"), "book-open")
        XCTAssertEqual(ServiceRole.icon(forPart: "Welcome team"), "hand-heart")
        XCTAssertEqual(ServiceRole.icon(forPart: "Sound"), "audio-lines")
        XCTAssertEqual(ServiceRole.icon(forPart: "Slides"), "presentation")
        XCTAssertEqual(ServiceRole.icon(forPart: "Kids"), "users")
        XCTAssertEqual(ServiceRole.icon(forPart: "Keys"), "piano", "default roles keep their icon")
        XCTAssertEqual(ServiceRole.icon(forPart: "Banner waver"), "user", "nothing fits: a neutral person")
        for name in ["book-open", "hand-heart", "audio-lines", "presentation", "users", "user"] {
            XCTAssertNotNil(PLIcon.symbols[name], "\(name) has a symbol")
        }
    }

    /// Intent (PLS-592): a part named for a lead instrument, such as Lead guitar, shows that instrument, not the leader's flag.
    func testALeadInstrumentShowsTheInstrumentNotTheFlag() {
        let guitar = ServiceRole.acousticGuitar.icon
        XCTAssertEqual(ServiceRole.icon(forPart: "Lead guitar"), guitar)
        XCTAssertEqual(ServiceRole.icon(forPart: "Lead bass"), guitar)
        XCTAssertEqual(ServiceRole.icon(forPart: "Worship leader"), ServiceRole.leader.icon, "a leader without an instrument keeps the flag")
    }
}
