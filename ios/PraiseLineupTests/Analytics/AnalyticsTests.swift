import XCTest

@testable import PraiseLineup

/// PRD 10 and tech spec 14: anonymous signals only, with no title, text, name or id, and none from Just me before sign-in.
final class AnalyticsTests: XCTestCase {
    private func make(appID: String = "APP-1", enabled: Bool = true, signedIn: Bool = true) -> (Analytics, UserDefaults) {
        let defaults = UserDefaults(suiteName: "AnalyticsTests-\(UUID().uuidString)")!
        return (Analytics(appID: appID, enabled: enabled, defaults: defaults, signedIn: { signedIn }, send: { _ in }), defaults)
    }

    private func entry(_ analytics: Analytics, _ signal: AnalyticsSignal) throws -> [String: Any] {
        let data = try XCTUnwrap(analytics.body(for: signal))
        let list = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        return try XCTUnwrap(list.first)
    }

    func testTheFourSignalsCarryOnlyFixedWords() throws {
        let (analytics, _) = make()
        let practice = AnalyticsSignal.practiceStarted(.metronome, AnalyticsPracticeContext(group: .church, nextDate: .tomorrow))
        let sent: [AnalyticsSignal] = [.screenOpened(.library), practice, .stageModeUsed, .setlistPublished]
        XCTAssertEqual(
            try sent.map { try entry(analytics, $0)["type"] as? String },
            ["PraiseLineup.screenOpened", "PraiseLineup.practiceStarted", "PraiseLineup.stageModeUsed", "PraiseLineup.setlistPublished"])
        let words: [[String]] = [
            AnalyticsScreen.allCases.map(\.rawValue),
            AnalyticsPractice.allCases.map(\.rawValue),
            AnalyticsGroup.allCases.map(\.rawValue),
            AnalyticsNextDate.allCases.map(\.rawValue),
            ["screen", "tool", "group", "nextDate"],
        ]
        let allowed = Set(words.joined())
        for signal in sent {
            let e = try entry(analytics, signal)
            XCTAssertEqual(Set(e.keys), ["appID", "clientUser", "sessionID", "type", "payload"])
            let payload = try XCTUnwrap(e["payload"] as? [String: String])
            for (k, v) in payload { XCTAssertTrue(allowed.contains(k) && allowed.contains(v), "\(k)=\(v)") }
        }
        XCTAssertEqual(try entry(analytics, .screenOpened(.tools))["payload"] as? [String: String], ["screen": "tools"])
    }

    func testThePersonIsAHashOfARandomNumberKeptOnThisInstall() throws {
        let (analytics, defaults) = make()
        let first = try XCTUnwrap(try entry(analytics, .stageModeUsed)["clientUser"] as? String)
        XCTAssertEqual(first.count, 64)
        XCTAssertEqual(try entry(analytics, .setlistPublished)["clientUser"] as? String, first)
        let raw = try XCTUnwrap(defaults.string(forKey: "plAnalyticsInstall"))
        XCTAssertNotEqual(raw, first)
    }

    /// Intent (the privacy page: Start over erases everything on this device): after an erase the signals count as a new install's, under
    /// a new number and a new session, so nothing ties them to the person before.
    func testErasingThisDeviceStartsANewNumberAndSession() throws {
        let (analytics, defaults) = make()
        let before = try entry(analytics, .stageModeUsed)
        let kept = try XCTUnwrap(defaults.string(forKey: "plAnalyticsInstall"))

        analytics.forgetInstall()

        XCTAssertNil(defaults.string(forKey: "plAnalyticsInstall"), "the install's number outlived the erase")
        let after = try entry(analytics, .stageModeUsed)
        XCTAssertNotEqual(after["clientUser"] as? String, before["clientUser"] as? String)
        XCTAssertNotEqual(after["sessionID"] as? String, before["sessionID"] as? String)
        XCTAssertNotEqual(defaults.string(forKey: "plAnalyticsInstall"), kept)
    }

    func testNothingIsSentWithoutAnAppIDOrWhenDisabled() {
        XCTAssertNil(make(appID: "").0.body(for: .stageModeUsed))
        let (analytics, _) = make()
        analytics.disable()
        XCTAssertNil(analytics.body(for: .stageModeUsed))
    }

    func testJustMeSendsNothingBeforeSignIn() {
        let (analytics, _) = make(signedIn: false)
        XCTAssertNil(analytics.body(for: .screenOpened(.sunday)))
        let context = AnalyticsPracticeContext(group: .church, nextDate: .tomorrow)
        XCTAssertNil(analytics.body(for: .practiceStarted(.metronome, context)))
        XCTAssertNil(analytics.body(for: .stageModeUsed))
    }

    func testAScreenIsCountedOnceUntilItChanges() async throws {
        let box = SentBox()
        let analytics = Analytics(
            appID: "APP-1", defaults: UserDefaults(suiteName: "AnalyticsTests-\(UUID().uuidString)")!, signedIn: { true },
            send: { _ in
                await box.add()
            })
        analytics.screenOpened(.sunday)
        analytics.screenOpened(.sunday)
        analytics.screenOpened(.library)
        let deadline = ContinuousClock.now + .seconds(5)
        while await box.count < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        let count = await box.count
        XCTAssertEqual(count, 2)
    }

    func testAScreenOpenedBeforeSignInCountsOnceSignedIn() async throws {
        let box = SentBox()
        let signedIn = SignedInFlag()
        let analytics = Analytics(
            appID: "APP-1", defaults: UserDefaults(suiteName: "AnalyticsTests-\(UUID().uuidString)")!, signedIn: { signedIn.value },
            send: { _ in
                await box.add()
            })
        analytics.screenOpened(.sunday)
        signedIn.value = true
        analytics.screenOpened(.sunday)
        let deadline = ContinuousClock.now + .seconds(5)
        while await box.count < 1, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        let count = await box.count
        XCTAssertEqual(count, 1)
    }
}

private final class SignedInFlag: @unchecked Sendable {
    var value = false
}

private actor SentBox {
    private(set) var count = 0
    func add() { count += 1 }
}
