import XCTest

@testable import PraiseLineup

/// Intent (PLS-277, PRD 6.1 F): the Stage Focus filter opens stage mode and hides feed badges while the Focus is on, and
/// Settings > Stage Focus setup walks the person through the rest.
@MainActor
final class StageFocusTests: XCTestCase {
    private func makeState() -> (StageFocusState, UserDefaults) {
        let defaults = UserDefaults(suiteName: "pl-stagefocus-\(UUID().uuidString)")!
        return (StageFocusState(defaults: defaults), defaults)
    }

    func testTurningTheFocusOnOpensStageModeOnceAndHidesBadges() {
        let (state, _) = makeState()
        XCTAssertEqual(state.badge(3), 3, "with the Focus off the feed badge shows")
        XCTAssertTrue(state.turnOn(opensStage: true, hidesBadges: true), "the first activation opens stage mode")
        XCTAssertTrue(state.isOn)
        XCTAssertEqual(state.badge(3), 0, "the feed badge is hidden while the Focus is on")
        XCTAssertFalse(state.turnOn(opensStage: true, hidesBadges: true), "a second report of the same Focus does not open stage mode again")
        state.turnOff()
        XCTAssertEqual(state.badge(3), 3, "the badge returns when the Focus ends")
        XCTAssertTrue(state.turnOn(opensStage: true, hidesBadges: true), "the next time it turns on, stage mode opens again")
    }

    func testTheFilterChoicesAreKept() {
        let (state, defaults) = makeState()
        XCTAssertFalse(state.turnOn(opensStage: false, hidesBadges: false), "Open stage mode switched off leaves the app where it is")
        XCTAssertEqual(state.badge(2), 2, "Hide feed badges switched off keeps them")
        let reread = StageFocusState(defaults: defaults)
        XCTAssertTrue(reread.isOn && !reread.opensStage && !reread.hidesBadges, "a launch while the Focus is on reads what the filter chose")
    }

    func testTheFilterTurnsTheFocusOnAndTheDefaultsTurnItOff() async throws {
        let shared = StageFocusState.shared
        shared.turnOff()
        let filter = StageFocusFilter()
        filter.opensStage = true
        filter.hidesBadges = true
        _ = try await filter.perform()
        XCTAssertTrue(shared.isOn, "the filter turns the Stage Focus on")
        _ = try await StageFocusFilter().perform()
        XCTAssertFalse(shared.isOn, "iOS runs the filter with its default values when the Focus ends, and that turns the Stage Focus off")
    }

    func testASavedOnOlderThanTwelveHoursReadsAsOff() {
        let (state, defaults) = makeState()
        var now = Date()
        state.turnOn(opensStage: true, hidesBadges: true)
        let thirteenHoursAgo = now.addingTimeInterval(-13 * 60 * 60)
        defaults.set(thirteenHoursAgo, forKey: "stageFocusOnTime")
        let reread = StageFocusState(defaults: defaults, clock: { now })
        XCTAssertFalse(reread.isOn, "a saved on time older than 12 hours reads as off")
    }

    func testARecentSavedOnReadsAsOn() {
        let (state, defaults) = makeState()
        let now = Date()
        state.turnOn(opensStage: true, hidesBadges: true)
        let elevenHoursAgo = now.addingTimeInterval(-11 * 60 * 60)
        defaults.set(elevenHoursAgo, forKey: "stageFocusOnTime")
        let reread = StageFocusState(defaults: defaults, clock: { now })
        XCTAssertTrue(reread.isOn, "a recent on time reads as on")
    }
}
