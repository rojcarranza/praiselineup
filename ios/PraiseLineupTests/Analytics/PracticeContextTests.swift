import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-751 part 1, measure practice): each practice start says the kind of group open and how many days are left to the person's
/// next date, as one of none, 0, 1, 2-3 or 4+, and nothing else.
@MainActor
final class PracticeContextTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-practice-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    /// Thursday 26 November 2026 at 20:00 local time: late in the day, so a date tomorrow morning is under a day away but one calendar day.
    private let now: Date = {
        var c = Calendar.current
        c.timeZone = .current
        return c.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 20))!
    }()

    private func at(days: Int, hour: Int) -> Date {
        let day = Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.startOfDay(for: now))!
        return Calendar.current.date(byAdding: .hour, value: hour, to: day)!
    }

    private func store(in kind: GroupKind, dates: [Date]) -> Store {
        let store = Store(directory: dir.appendingPathComponent(UUID().uuidString, isDirectory: true))
        let user = UserDTO(id: UUID(), displayName: "Ruth Jansen", ageConfirmed16: true)
        let group = GroupDTO(id: UUID(), name: "Hillside Band", country: "NL", ccliLicenceNumber: nil, role: .member, kind: kind)
        store.setAccount(AccountSnapshot(user: user, church: group))
        store.mutate { $0.services = dates.enumerated().map { GroupDate(id: "date-\($0.offset)", date: $0.element) } }
        return store
    }

    func testTheBucketCountsCalendarDaysToTheNextDate() {
        let cases: [(days: Int, hour: Int, bucket: String)] = [(0, 21, "0"), (1, 9, "1"), (2, 9, "2-3"), (3, 23, "2-3"), (4, 0, "4+"), (12, 10, "4+")]
        for c in cases {
            XCTAssertEqual(
                store(in: .band, dates: [at(days: c.days, hour: c.hour)]).practiceContext(now: now).nextDate.rawValue, c.bucket,
                "a date \(c.days) days on at \(c.hour):00")
        }
    }

    func testTheSoonestComingDateCountsAndAPastOneDoesNot() {
        let context = store(in: .church, dates: [at(days: -1, hour: 10), at(days: 6, hour: 10), at(days: 2, hour: 10)]).practiceContext(now: now)
        XCTAssertEqual(context, AnalyticsPracticeContext(group: .church, nextDate: .twoOrThree))
        XCTAssertEqual(store(in: .band, dates: [at(days: -2, hour: 10)]).practiceContext(now: now), AnalyticsPracticeContext(group: .band, nextDate: .none))
    }

    func testAJustMePlayerHasNoGroupAndNoDate() {
        let store = Store(directory: dir.appendingPathComponent(UUID().uuidString, isDirectory: true))
        store.startJustMe(starterSongs: false)
        XCTAssertEqual(store.practiceContext(now: now), AnalyticsPracticeContext(group: .justMe, nextDate: .none))
    }

    func testThePracticeSignalCarriesOnlyTheToolTheGroupAndTheBucket() throws {
        let defaults = UserDefaults(suiteName: "PracticeContextTests-\(UUID().uuidString)")!
        let analytics = Analytics(appID: "APP-1", defaults: defaults, signedIn: { true }, send: { _ in })
        let context = store(in: .band, dates: [at(days: 2, hour: 19)]).practiceContext(now: now)
        let data = try XCTUnwrap(analytics.body(for: .practiceStarted(.backingBand, context)))
        let entry = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first)
        XCTAssertEqual(entry["type"] as? String, "PraiseLineup.practiceStarted")
        XCTAssertEqual(entry["payload"] as? [String: String], ["tool": "backingBand", "group": "band", "nextDate": "2-3"])
    }
}
