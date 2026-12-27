import XCTest

@testable import Domain

/// Intent (issue #1521): when another person signs in on a phone the last person's practice days are gone, and when the same person signs in
/// again they stay. That sign-in reaches the practice log is `SessionTests`' to check.
@MainActor
final class PracticeModelTests: XCTestCase {
    private let anna = UUID(uuidString: "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A")!
    private let daniel = UUID(uuidString: "9DA417F8-4019-42AF-B2B2-5CA463ED2D9A")!
    private let wednesday = PracticeDay(key: "2026-11-11")!
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "pl-practice-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }
    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    private func practised(by person: UUID?) -> PracticeModel {
        let model = PracticeModel(defaults: defaults)
        if let person { model.handOver(to: person) }
        model.send(.played(song: "abide", seconds: PracticeLog.practisedSeconds, day: wednesday))
        model.setWeeklyGoal(5)
        model.setReminder(on: true)
        model.setReminderMinutes(7 * 60)
        return model
    }

    func testAnotherPersonStartsWithNoPracticeAndTheirOwnChoices() {
        practised(by: anna).handOver(to: daniel)
        let reopened = PracticeModel(defaults: defaults)
        XCTAssertEqual(reopened.log, PracticeLog())
        XCTAssertEqual(reopened.weeklyGoal, 3, "a new install's goal")
        XCTAssertFalse(reopened.reminderOn, "Anna's reminder does not reach Daniel")
        XCTAssertEqual(reopened.reminderMinutes, 18 * 60)
    }

    func testTheSamePersonKeepsTheirPracticeAndChoices() {
        _ = practised(by: anna)
        let reopened = PracticeModel(defaults: defaults)
        reopened.handOver(to: anna)
        XCTAssertTrue(reopened.log.isPractiseDay(wednesday))
        XCTAssertEqual(reopened.weeklyGoal, 5)
        XCTAssertTrue(reopened.reminderOn)
        XCTAssertEqual(reopened.reminderMinutes, 7 * 60)
    }

    /// A Just me player who signs in for the first time keeps their days, also on a phone another person erased.
    func testPracticeFromBeforeAnyoneSignedInGoesToTheFirstWhoDoes() {
        practised(by: anna).forget()
        let model = practised(by: nil)
        model.handOver(to: daniel)
        XCTAssertTrue(model.log.isPractiseDay(wednesday), "Daniel's own days, from before he signed in")
        model.handOver(to: anna)
        XCTAssertFalse(model.log.isPractiseDay(wednesday), "and his from then on")
    }
}
