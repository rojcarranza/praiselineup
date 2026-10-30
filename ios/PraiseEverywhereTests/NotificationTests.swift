import EventKit
import XCTest
@testable import PraiseEverywhere

/// Intent (captain's backend plan, piece 7): notification settings with each kind muted on its own, push that reaches the server,
/// and Add my services to Calendar writing one event per Sunday with the person's part and keeping it right after a rota change.
/// The push payloads are the shapes the server's `PushPayload` encodes (backend repository, `Push.swift`).
@MainActor
final class NotificationTests: XCTestCase {
    private var suite: UserDefaults!
    private let suiteName = "pe-notification-tests"

    override func setUp() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        suite = UserDefaults(suiteName: suiteName)
        StubServer.reset()
    }
    override func tearDown() async throws { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    private func payload(_ json: String) -> [AnyHashable: Any] {
        try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [AnyHashable: Any]
    }

    // MARK: Muting

    private let announcement = #"{"aps":{"alert":{"body":"New announcement in Sunday band"},"sound":"default","thread-id":"3B0481C8"},"kind":"post","teamID":"3B0481C8","postID":"A1"}"#
    private let prayer = #"{"aps":{"alert":{"body":"New prayer request in Sunday band"},"sound":"default","thread-id":"3B0481C8"},"kind":"post","teamID":"3B0481C8","postID":"A2"}"#

    func testEachKindIsMutedOnItsOwnAndTheChoiceSurvivesARelaunch() {
        let settings = NotificationSettings(defaults: suite)
        XCTAssertTrue(settings.allows(userInfo: payload(announcement)))
        settings.setMuted(.announcement, true)
        XCTAssertFalse(settings.allows(userInfo: payload(announcement)), "a muted announcement is not shown")
        XCTAssertTrue(settings.allows(userInfo: payload(prayer)), "a prayer request is a different kind")
        XCTAssertTrue(settings.allows(userInfo: payload(#"{"kind":"lineup"}"#)))
        let again = NotificationSettings(defaults: suite)
        XCTAssertEqual(again.muted, [.announcement])
        again.setMuted(.announcement, false)
        XCTAssertTrue(NotificationSettings(defaults: suite).allows(userInfo: payload(announcement)))
    }

    func testAPushIsPlacedByItsKindAndWhatIsNotUnderstoodIsNeverMuted() {
        XCTAssertEqual(NotificationKind.of(userInfo: payload(announcement)), .announcement)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(prayer)), .teamPost)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"post","postKind":"announcement"}"#)), .announcement)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"post","postKind":"devotion"}"#)), .teamPost)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"lineup"}"#)), .lineup)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"rota"}"#)), .rota)
        XCTAssertNil(NotificationKind.of(userInfo: payload(#"{"kind":"something-new"}"#)))
        let all = NotificationSettings(defaults: suite)
        NotificationKind.allCases.forEach { all.setMuted($0, true) }
        XCTAssertTrue(all.allows(userInfo: payload(#"{"kind":"something-new"}"#)))
    }

    func testATappedPushOpensSundayOrTeam() {
        XCTAssertEqual(PushModel.section(for: payload(#"{"kind":"lineup"}"#)), .sunday)
        XCTAssertEqual(PushModel.section(for: payload(#"{"kind":"rota"}"#)), .sunday)
        XCTAssertEqual(PushModel.section(for: payload(announcement)), .team)
    }

    // MARK: Telling the server

    private func api() -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        return APIClient(baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config), token: { "tok" })
    }

    func testThePhoneIsGivenToTheServerWithItsMutedKindsAgainWhenTheyChangeAndRemovedOnSignOut() async throws {
        let token = String(repeating: "ab", count: 32)
        StubServer.routes = ["PUT devices/\(token)": (204, ""), "DELETE devices/\(token)": (204, "")]
        let settings = NotificationSettings(defaults: suite)
        let push = PushModel(settings: settings)
        await push.register(using: api())
        XCTAssertEqual(StubServer.log, [], "no token yet, nothing to send")

        push.didRegister(deviceToken: Data(repeating: 0xab, count: 32))
        XCTAssertEqual(push.deviceToken, token)
        await push.register(using: api())
        await push.register(using: api())
        XCTAssertEqual(StubServer.log, ["PUT devices/\(token)"], "the same token and mutes go once")
        let first = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT devices/\(token)"])) as? [String: Any]
        XCTAssertEqual(first?["environment"] as? String, "sandbox")
        XCTAssertEqual(first?["muted"] as? [String], [])

        settings.setMuted(.rota, true)
        settings.setMuted(.announcement, true)
        await push.register(using: api())
        XCTAssertEqual(StubServer.log.count, 2)
        let second = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT devices/\(token)"])) as? [String: Any]
        XCTAssertEqual(second?["muted"] as? [String], ["announcement", "rota"])

        push.unregister(using: api())
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(StubServer.log.last, "DELETE devices/\(token)")
    }

    func testSigningOutStopsPushForThePersonWhoWasSignedIn() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pe-push-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(store: ChurchStore(directory: dir), storage: MemorySessionStorage(token: "old-session"), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        let push = PushModel(settings: NotificationSettings(defaults: suite))
        push.didRegister(deviceToken: Data(repeating: 0xcd, count: 32))
        StubServer.routes = ["DELETE devices/\(String(repeating: "cd", count: 32))": (204, "")]
        var ended: String?
        account.onSignOut = { api in ended = api.token(); push.unregister(using: api) }
        account.signOut()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(ended, "old-session", "the request still carries the session that is ending")
        XCTAssertEqual(StubServer.log, ["DELETE devices/\(String(repeating: "cd", count: 32))"])
    }

    // MARK: Calendar

    private func sunday(_ day: Int, _ assignments: [String: String]) -> Service {
        Service(id: "s\(day)", date: Service.sunday(year: 2026, month: 11, day: day), assignments: assignments)
    }
    private let now = Service.sunday(year: 2026, month: 10, day: 30)

    private final class RecordingCalendar: CalendarWriting {
        var allows = true
        var events: [String: CalendarEntry] = [:]
        var saves = 0
        func requestAccess() async -> Bool { allows }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
            saves += 1
            let key = id ?? "event-\(events.count + saves)"
            events[key] = entry
            return key
        }
        func remove(_ id: String) { events[id] = nil }
    }

    func testOneEventPerUpcomingServiceWithThePersonsPartsAndNothingForOthersOrThePast() {
        let anna = SampleChurch.schedule
        let plan = CalendarPlan.entries(services: anna, me: "Anna Visser", team: "Sunday band", now: now)
        XCTAssertEqual(Set(plan.keys), ["n1", "n8", "n22"], "the 15 November Sunday has Anna on no part")
        XCTAssertEqual(plan["n1"]?.title, "Sunday band · Leader, Acoustic guitar")
        XCTAssertEqual(plan["n1"]?.start, Service.sunday(year: 2026, month: 11, day: 1))
        XCTAssertEqual(plan["n1"]?.end, Service.sunday(year: 2026, month: 11, day: 1).addingTimeInterval(90 * 60))
        let past = CalendarPlan.entries(services: anna, me: "Anna Visser", team: "Sunday band", now: Service.sunday(year: 2026, month: 11, day: 10))
        XCTAssertEqual(Set(past.keys), ["n22"])
    }

    func testCalendarFollowsTheRotaAndTurningItOffRemovesWhatItWrote() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertTrue(writer.events.isEmpty, "off writes nothing")

        await calendar.turnOn()
        XCTAssertTrue(calendar.isOn)
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.events.values.map(\.title).sorted(), ["Sunday band · Keys", "Sunday band · Keys"])
        XCTAssertEqual(writer.saves, 2)

        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.saves, 2, "nothing changed, nothing written")

        // The leader gives 1 November's bass to Daniel as well and takes him off the 8th.
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker", "Bass": "Daniel Bakker"]), sunday(8, ["Keys": "Lotte Smit"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.events.values.map(\.title), ["Sunday band · Keys, Bass"], "changed in place, and the 8th taken away")
        XCTAssertEqual(writer.saves, 3)

        let relaunched = CalendarSync(writer: writer, defaults: suite)
        XCTAssertTrue(relaunched.isOn)
        relaunched.turnOff()
        XCTAssertTrue(writer.events.isEmpty)
        XCTAssertFalse(CalendarSync(writer: writer, defaults: suite).isOn)
    }

    func testCalendarStaysOffWithTheReasonWhenAccessIsRefused() async {
        let writer = RecordingCalendar()
        writer.allows = false
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        XCTAssertFalse(calendar.isOn)
        XCTAssertNotNil(calendar.problem)
    }

    /// The real calendar on the simulator, when it was allowed first: `xcrun simctl privacy <device> grant calendar com.rojcarranza.praiseeverywhere`.
    func testTheRealCalendarGetsTheEventAndTheRotaChangeUpdatesIt() async throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw XCTSkip("Calendar access was not granted to the app.") }
        let team = "Sunday band \(UUID().uuidString.prefix(6))"
        let calendar = CalendarSync(writer: EventKitCalendar(), defaults: suite)
        await calendar.turnOn()
        let start = Date().addingTimeInterval(3 * 86_400)
        func service(_ roles: [String: String]) -> Service { Service(id: "live", date: start, assignments: roles) }
        func found() -> [EKEvent] {
            let store = EKEventStore()
            return store.events(matching: store.predicateForEvents(withStart: start.addingTimeInterval(-3600), end: start.addingTimeInterval(7200), calendars: nil)).filter { $0.title.hasPrefix(team) }
        }
        defer { calendar.turnOff() }
        calendar.refresh(services: [service(["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: team)
        XCTAssertEqual(found().map(\.title), ["\(team) · Keys"])
        XCTAssertEqual(try XCTUnwrap(found().first).startDate.timeIntervalSince(start), 0, accuracy: 1)
        calendar.refresh(services: [service(["Keys": "Daniel Bakker", "Bass": "Daniel Bakker"])], me: "Daniel Bakker", team: team)
        XCTAssertEqual(found().map(\.title), ["\(team) · Keys, Bass"], "updated, not duplicated")
        calendar.refresh(services: [service(["Keys": "Lotte Smit"])], me: "Daniel Bakker", team: team)
        XCTAssertEqual(found().count, 0)
    }
}
