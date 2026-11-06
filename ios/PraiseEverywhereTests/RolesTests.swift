import XCTest
@testable import PraiseEverywhere

/// Intent (PLS-85 piece 1, the captain's ask): a group can add a role the default list lacks, such as Devotion, that shows on every date;
/// a role's icon is guessed from its name with a neutral fallback; a group holds up to twenty roles.
@MainActor
final class RolesTests: XCTestCase {
    private func makeStore() -> ChurchStore {
        ChurchStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pe-roles-\(UUID().uuidString)"))
    }

    func testAddedRoleShowsOnEveryDateAndUnassigned() {
        let store = makeStore()
        XCTAssertTrue(store.addRole("  Devotion "))
        XCTAssertEqual(store.parts.last, "Devotion")
        XCTAssertTrue(store.services.allSatisfy { $0.member(for: "Devotion") == nil }, "unassigned until filled")
        XCTAssertEqual(store.parts.count, ServiceRole.allCases.count + 1)
    }

    func testAddedRoleSurvivesARelaunch() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-roles-\(UUID().uuidString)")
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
            XCTAssertNotNil(PEIcon.symbols[name], "\(name) has a symbol")
        }
    }
}
