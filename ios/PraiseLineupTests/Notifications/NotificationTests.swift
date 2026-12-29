import EventKit
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (captain's backend plan, piece 7): notification settings with each kind muted on its own, push that reaches the server,
/// and Add my services to Calendar writing one event per Sunday with the person's part and keeping it right after a rota change.
/// The push payloads are the shapes the server's `PushPayload` encodes (backend repository, `Push.swift`).
@MainActor
final class NotificationTests: XCTestCase {
    private var suite: UserDefaults!
    private let suiteName = "pl-notification-tests"
    private var dir: URL!

    override func setUp() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        suite = UserDefaults(suiteName: suiteName)
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-notification-\(UUID().uuidString)", isDirectory: true)
        StubServer.reset()
    }
    override func tearDown() async throws {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: dir)
    }

    private func payload(_ json: String) -> [AnyHashable: Any] {
        try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [AnyHashable: Any]
    }

    // MARK: Muting

    private let announcement =
        #"{"aps":{"alert":{"body":"New announcement in Sunday band"},"sound":"default","thread-id":"3B0481C8"},"kind":"post","teamID":"3B0481C8","postID":"A1"}"#
    private let post =
        #"{"aps":{"alert":{"body":"New post in Sunday band"},"sound":"default","thread-id":"3B0481C8"},"kind":"post","postKind":"post","teamID":"3B0481C8","postID":"A2"}"#
    /// The server's `PushPayload.postReported` and `PushPayload.dateMoved` (backend PR #112), as its JSON encoder writes them: ids in capitals,
    /// absent fields left out.
    private let team = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
    private let sundayID = "14F4D73A-BD66-42E5-A0E4-0F10380D4F0E"
    private var report: String {
        #"{"aps":{"alert":{"body":"A post was reported in Sunday band"},"sound":"default","thread-id":"\#(team)"},"kind":"report","teamID":"\#(team)","postID":"6D1F5E0A-3C2B-4A8E-9F7D-2B1C0E9A8D7F"}"#
    }
    private var moved: String {
        #"{"aps":{"alert":{"body":"Schedule changed for Sunday band"},"sound":"default","thread-id":"\#(team)"},"kind":"moved","teamID":"\#(team)","sundayID":"\#(sundayID)"}"#
    }

    func testEachKindIsMutedOnItsOwnAndTheChoiceSurvivesARelaunch() {
        let settings = NotificationSettings(defaults: suite)
        XCTAssertTrue(settings.allows(userInfo: payload(announcement)))
        settings.setMuted(.announcement, true)
        XCTAssertFalse(settings.allows(userInfo: payload(announcement)), "a muted announcement is not shown")
        XCTAssertTrue(settings.allows(userInfo: payload(post)), "a post is a different kind")
        XCTAssertTrue(settings.allows(userInfo: payload(#"{"kind":"lineup"}"#)))
        let again = NotificationSettings(defaults: suite)
        XCTAssertEqual(again.muted, [.announcement])
        again.setMuted(.announcement, false)
        XCTAssertTrue(NotificationSettings(defaults: suite).allows(userInfo: payload(announcement)))
        // PLS-7: a devotion, a prayer request or anything else is a post, silenced by Team posts and not by Announcements.
        again.setMuted(.teamPost, true)
        XCTAssertFalse(again.allows(userInfo: payload(post)), "a muted post is not shown")
        XCTAssertTrue(again.allows(userInfo: payload(announcement)))
    }

    func testAPushIsPlacedByItsKindAndWhatIsNotUnderstoodIsNeverMuted() {
        XCTAssertEqual(NotificationKind.of(userInfo: payload(announcement)), .announcement)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(post)), .teamPost)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"post","postKind":"announcement"}"#)), .announcement)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"post","postKind":"devotion"}"#)), .teamPost)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"lineup"}"#)), .lineup)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"rota"}"#)), .rota)
        XCTAssertNil(NotificationKind.of(userInfo: payload(#"{"kind":"something-new"}"#)))
        let all = NotificationSettings(defaults: suite)
        for kind in NotificationKind.allCases { all.setMuted(kind, true) }
        XCTAssertTrue(all.allows(userInfo: payload(#"{"kind":"something-new"}"#)))
    }

    /// Intent (PLS-350, backend TECH-SPEC 3d): a moved date is muted with Rota changes, as the server mutes it; a report asks a leader to
    /// review it, so no switch silences it while the app is open either.
    func testAMovedDateIsARotaChangeAndAReportIsNeverMuted() {
        let settings = NotificationSettings(defaults: suite)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(moved)), .rota)
        settings.setMuted(.rota, true)
        XCTAssertFalse(settings.allows(userInfo: payload(moved)), "a muted rota change is not shown")
        for kind in NotificationKind.allCases { settings.setMuted(kind, true) }
        XCTAssertTrue(settings.allows(userInfo: payload(report)))
    }

    /// Intent (PLS-350): a tapped "A post was reported" push opens the leader's review list on Groups, and a tapped "Schedule changed" push
    /// opens that date on Home; every other kind still opens Home or Groups.
    func testATappedPushOpensItsSectionAndAReportOrAMovedDateItsPage() {
        XCTAssertEqual(PushDestination(userInfo: payload(#"{"kind":"lineup"}"#)), .section(.lineup), "a setlist push that names no date still opens Home")
        XCTAssertEqual(PushDestination(userInfo: payload(#"{"kind":"rota"}"#)), .section(.lineup))
        for kind in ["lineup", "rota", "unavailable"] {
            let named = PushDestination(userInfo: payload(#"{"kind":"\#(kind)","teamID":"\#(team)","sundayID":"\#(sundayID)"}"#))
            XCTAssertEqual(named.page, .date(sundayID), "\(kind) opens that date's page, as moved does")
            XCTAssertEqual(named.team, UUID(uuidString: team))
        }
        XCTAssertEqual(NotificationKind.of(userInfo: payload(#"{"kind":"unavailable"}"#)), .rota, "muted with rota changes, as the server does")
        XCTAssertEqual(PushDestination(userInfo: payload(announcement)), .section(.team))
        XCTAssertNil(PushDestination(userInfo: payload(announcement)).page)

        let reported = PushDestination(userInfo: payload(report))
        XCTAssertEqual(reported, .reports(team: UUID(uuidString: team)))
        XCTAssertEqual(reported.section, .team)
        XCTAssertEqual(reported.page, .reports)

        let date = PushDestination(userInfo: payload(moved))
        XCTAssertEqual(date.section, .lineup)
        XCTAssertEqual(date.page, .date(sundayID), "the date's page, under the id the app keeps a server date by")
        XCTAssertEqual(date.team, UUID(uuidString: team))
    }

    // MARK: Day-before reminder

    /// The server's `PushPayload.dayBefore` (backend TECH-SPEC 3h), as its JSON encoder writes it: the songs by id only, in the setlist's
    /// order, so no title goes through Apple's push service.
    private let holy = "4A0DB1BB-1B66-40CF-BFFC-636ED1A59F03"
    private let grace = "BBBBBBBB-0000-4000-8000-000000000001"
    private let psalm = "BBBBBBBB-0000-4000-8000-000000000002"
    private func reminder(_ songIDs: [String]) -> String {
        let count = songIDs.count == 1 ? "1 song" : "\(songIDs.count) songs"
        let ids = songIDs.map { #""\#($0)""# }.joined(separator: ",")
        return
            #"{"aps":{"alert":{"title":"Tomorrow's service in Sunday band","body":"\#(count) not marked Ready yet"},"sound":"default","thread-id":"\#(team)","mutable-content":1},"kind":"reminder","teamID":"\#(team)","sundayID":"\#(sundayID)","songIDs":[\#(ids)]}"#
    }

    /// Intent (PLS-331): "A push the day before, listing the songs you have not marked Ready." It has a switch of its own, and a tapped
    /// reminder opens the date it is about.
    func testADayBeforeReminderHasItsOwnSwitchAndOpensItsDate() {
        let settings = NotificationSettings(defaults: suite)
        XCTAssertEqual(NotificationKind.of(userInfo: payload(reminder([holy]))), .reminder)
        for kind in NotificationKind.allCases where kind != .reminder { settings.setMuted(kind, true) }
        XCTAssertTrue(settings.allows(userInfo: payload(reminder([holy]))), "only its own switch silences it")
        settings.setMuted(.reminder, true)
        XCTAssertFalse(settings.allows(userInfo: payload(reminder([holy]))))

        let date = PushDestination(userInfo: payload(reminder([holy])))
        XCTAssertEqual(date.section, .lineup)
        XCTAssertEqual(date.page, .date(sundayID))
        XCTAssertEqual(date.team, UUID(uuidString: team))
    }

    /// Intent (PLS-331): the reminder lists the songs not marked Ready. The phone names them from the titles the app keeps in the shared
    /// folder, in the server's order; a song it has no title for is counted, and a phone that knows none of them keeps the server's words.
    func testTheReminderNamesTheSongsNotMarkedReadyFromTheSharedFile() throws {
        let songs = ReminderSongs(titles: [holy: "Holy", grace: "Amazing Grace", psalm: "Psalm 23"])
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        XCTAssertNil(ReminderSongs.read(in: dir), "nothing is written yet")
        try songs.write(in: dir)
        let shared = try XCTUnwrap(ReminderSongs.read(in: dir))
        XCTAssertEqual(shared.body(userInfo: payload(reminder([grace, holy]))), "Not marked Ready: Amazing Grace and Holy")
        XCTAssertEqual(
            shared.body(userInfo: payload(reminder([psalm, holy, "0D5E1C2B-0000-4000-8000-00000000FFFF"]))),
            "Not marked Ready: Psalm 23, Holy, and 1 more")
        XCTAssertEqual(shared.body(userInfo: payload(reminder([holy.lowercased()]))), "Not marked Ready: Holy", "the same song in lower case")
        XCTAssertNil(shared.body(userInfo: payload(reminder(["0D5E1C2B-0000-4000-8000-00000000FFFF"]))))
        XCTAssertNil(shared.body(userInfo: payload(moved)), "no other push is rewritten")
    }

    // MARK: Telling the server

    private func api() -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        return APIClient(baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config), token: { "tok" })
    }

    func testThePhoneIsGivenToTheServerWithItsMutedKindsAgainWhenTheyChangeAndRemovedOnSignOut() async throws {
        let token = String(repeating: "ab", count: 32)
        StubServer.routes = ["PUT devices/\(token)": (204, ""), "DELETE devices/\(token)": (204, ""), "DELETE me/session": (204, "")]
        let settings = NotificationSettings(defaults: suite)
        let push = PushModel(settings: settings)
        push.client = { self.api() }
        await push.handle(.signedIn)
        XCTAssertEqual(StubServer.log, [], "no token yet, nothing to send")

        await push.handle(.token(token))
        await push.handle(.token(token))
        await push.handle(.signedIn)
        XCTAssertEqual(StubServer.log, ["PUT devices/\(token)"], "the same token and mutes go once")
        let first = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT devices/\(token)"])) as? [String: Any]
        XCTAssertEqual(first?["environment"] as? String, "sandbox")
        XCTAssertEqual(first?["muted"] as? [String], [])

        settings.setMuted(.rota, true)
        settings.setMuted(.announcement, true)
        await push.mutesChanged()
        XCTAssertEqual(StubServer.log.count, 2)
        let second = try JSONSerialization.jsonObject(with: XCTUnwrap(StubServer.bodies["PUT devices/\(token)"])) as? [String: Any]
        XCTAssertEqual(second?["muted"] as? [String], ["announcement", "rota"])

        await push.handle(.signedOut(session: "tok"))
        XCTAssertEqual(StubServer.log.dropFirst(2), ["DELETE devices/\(token)", "DELETE me/session"])
        XCTAssertEqual(push.device.phase, .unsent)
    }

    private func signedInAccount(token: String = "old-session") -> AccountModel {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-push-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        return AccountModel(
            store: Store(directory: dir), storage: MemorySessionStorage(token: token), baseURL: URL(string: "https://pe.test")!,
            session: URLSession(configuration: config))
    }

    /// A phone with somebody signed in, its sign-in and push registration joined as the app joins them.
    private func signedInPhone(sinceLaunch: Bool = false) -> (AccountModel, PushModel) {
        let account = signedInAccount()
        let push = PushModel(settings: NotificationSettings(defaults: suite), signedIn: sinceLaunch)
        push.client = { account.api }
        account.onSessionEnd = { end in
            Task {
                if case .signedOut(let session) = end { await push.handle(.signedOut(session: session)) }
            }
        }
        return (account, push)
    }

    /// The device is removed with the session that is ending, before the server is told to end that session.
    func testSigningOutStopsPushForThePersonWhoWasSignedInBeforeTheSessionEnds() async throws {
        let device = String(repeating: "cd", count: 32)
        let (account, push) = signedInPhone()
        StubServer.routes = ["PUT devices/\(device)": (204, ""), "DELETE devices/\(device)": (204, ""), "DELETE me/session": (204, "")]
        await push.handle(.token(device))
        await push.handle(.signedIn)
        await account.signOut(.keepSongs)
        XCTAssertEqual(StubServer.log, ["PUT devices/\(device)", "DELETE devices/\(device)", "DELETE me/session"])
        XCTAssertEqual(push.device.phase, .unsent)
    }

    /// A sign-out while the register is on its way unregisters once it lands, still before the server is told to end the session.
    func testSigningOutWhileARegisterIsOnItsWayUnregistersBeforeTheSessionEnds() async throws {
        let device = String(repeating: "ab", count: 32)
        let (account, push) = signedInPhone()
        StubServer.routes = ["PUT devices/\(device)": (204, ""), "DELETE devices/\(device)": (204, ""), "DELETE me/session": (204, "")]
        StubServer.hold("PUT devices/\(device)")
        await push.handle(.token(device))
        let registering = Task { await push.handle(.signedIn) }
        await StubServer.waitUntilHeld("PUT devices/\(device)")
        let signingOut = Task { await account.signOut(.keepSongs) }
        while push.device.removals.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(StubServer.log, ["PUT devices/\(device)"], "the session stays live while the register is on its way")
        StubServer.release("PUT devices/\(device)")
        await signingOut.value
        await registering.value
        XCTAssertEqual(StubServer.log, ["PUT devices/\(device)", "DELETE devices/\(device)", "DELETE me/session"])
        XCTAssertEqual(push.device.phase, .unsent)
    }

    /// Intent (issue #1498): an unregister the server failed to answer goes again when the app comes back, and the server takes it only with
    /// the old session, so that session is ended after it and not before.
    func testAnUnregisterThatFailedGoesAgainBeforeTheSessionEnds() async throws {
        let device = String(repeating: "ab", count: 32)
        let (account, push) = signedInPhone()
        StubServer.routes = ["PUT devices/\(device)": (204, ""), "DELETE devices/\(device)": (503, ""), "DELETE me/session": (204, "")]
        await push.handle(.token(device))
        await push.handle(.signedIn)
        await account.signOut(.keepSongs)
        XCTAssertEqual(StubServer.log, ["PUT devices/\(device)", "DELETE devices/\(device)"], "the session stays live for the second try")
        StubServer.routes["DELETE devices/\(device)"] = (204, "")
        await push.handle(.appActive)
        XCTAssertEqual(
            StubServer.log, ["PUT devices/\(device)", "DELETE devices/\(device)", "DELETE devices/\(device)", "DELETE me/session"])
    }

    /// Intent (issue #1498): the app was just opened again, and Apple has not given this launch the token yet.
    func testSigningOutInAnAppJustOpenedAgainStopsPush() async throws {
        let device = String(repeating: "cd", count: 32)
        StubServer.routes = ["PUT devices/\(device)": (204, ""), "DELETE devices/\(device)": (204, ""), "DELETE me/session": (204, "")]
        let (_, closed) = signedInPhone()
        await closed.handle(.token(device))
        await closed.handle(.signedIn)
        let (account, push) = signedInPhone(sinceLaunch: true)
        await push.handle(.signedIn)
        StubServer.log = []
        await account.signOut(.keepSongs)
        XCTAssertEqual(StubServer.log, ["DELETE devices/\(device)", "DELETE me/session"])
        XCTAssertNil(NotificationSettings(defaults: suite).pushToken, "a signed-out phone keeps no token")
    }

    /// Intent (issue #1498): a backup carries the app's settings to another phone and never the sign-in, so a phone opened signed out does not
    /// take the kept token for its own: registering it would move the first phone's pushes.
    func testAPhoneOpenedSignedOutWaitsForItsOwnToken() async throws {
        let first = String(repeating: "ab", count: 32)
        let own = String(repeating: "ef", count: 32)
        StubServer.routes = ["PUT devices/\(first)": (204, ""), "PUT devices/\(own)": (204, "")]
        let (_, before) = signedInPhone()
        await before.handle(.token(first))
        await before.handle(.signedIn)
        let (_, push) = signedInPhone(sinceLaunch: false)
        StubServer.log = []
        await push.handle(.signedIn)
        await push.handle(.token(own))
        XCTAssertEqual(StubServer.log, ["PUT devices/\(own)"])
        XCTAssertEqual(NotificationSettings(defaults: suite).pushToken, own)
    }

    /// A 401 sign-out has no live session: nothing is sent, and a new sign-in registers the phone again.
    func testAnEndedSessionSendsNoDeleteAndTheNextSignInRegistersThePhone() async throws {
        let device = String(repeating: "ef", count: 32)
        StubServer.routes = ["PUT devices/\(device)": (204, "")]
        let push = PushModel(settings: NotificationSettings(defaults: suite))
        push.client = { self.api() }
        await push.handle(.token(device))
        await push.handle(.signedIn)
        await push.handle(.sessionGone)
        XCTAssertNil(NotificationSettings(defaults: suite).pushToken, "a signed-out phone keeps no token")
        await push.handle(.signedIn)
        XCTAssertEqual(StubServer.log, ["PUT devices/\(device)", "PUT devices/\(device)"], "no DELETE, and the second sign-in sends its own PUT")
    }

    // MARK: Calendar

    private func sunday(_ day: Int, _ assignments: [String: PersonKey]) -> GroupDate {
        GroupDate(id: "s\(day)", date: GroupDate.sunday(year: 2026, month: 11, day: day), assignments: assignments)
    }
    private let now = GroupDate.sunday(year: 2026, month: 10, day: 30)

    private final class RecordingCalendar: CalendarWriting {
        var allows = true
        var hasAccess = true
        var failing = false
        var events: [String: CalendarEntry] = [:]
        var saves = 0
        func requestAccess() async -> Bool { allows }
        func save(_ entry: CalendarEntry, replacing id: String?) throws -> String {
            if failing { throw NSError(domain: "calendar", code: 1) }
            saves += 1
            let key = id ?? "event-\(events.count + saves)"
            events[key] = entry
            return key
        }
        func remove(_ id: String) { events[id] = nil }
    }

    func testOneEventPerUpcomingServiceWithThePersonsPartsAndNothingForOthersOrThePast() {
        let anna = SampleGroup.schedule
        let plan = CalendarPlan.entries(services: anna, me: "Anna Visser", team: "Sunday band", now: now)
        XCTAssertEqual(Set(plan.keys), ["n1", "n8", "n22"], "the 15 November Sunday has Anna on no part")
        XCTAssertEqual(plan["n1"]?.title, "Sunday band · Leader, Acoustic guitar")
        XCTAssertEqual(plan["n1"]?.start, GroupDate.sunday(year: 2026, month: 11, day: 1))
        XCTAssertEqual(plan["n1"]?.end, GroupDate.sunday(year: 2026, month: 11, day: 1).addingTimeInterval(90 * 60))
        let past = CalendarPlan.entries(services: anna, me: "Anna Visser", team: "Sunday band", now: GroupDate.sunday(year: 2026, month: 11, day: 10))
        XCTAssertEqual(Set(past.keys), ["n22"])
    }

    func testCalendarFollowsTheRotaAndTurningItOffRemovesWhatItWrote() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertTrue(writer.events.isEmpty, "off writes nothing")

        await calendar.turnOn()
        XCTAssertTrue(calendar.isOn)
        calendar.refresh(
            services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.events.values.map(\.title).sorted(), ["Sunday band · Keys", "Sunday band · Keys"])
        XCTAssertEqual(writer.saves, 2)

        calendar.refresh(
            services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.saves, 2, "nothing changed, nothing written")

        // The leader gives 1 November's bass to Daniel as well and takes him off the 8th.
        calendar.refresh(
            services: [sunday(1, ["Keys": "Daniel Bakker", "Bass": "Daniel Bakker"]), sunday(8, ["Keys": "Lotte Smit"])], me: "Daniel Bakker",
            team: "Sunday band", now: now)
        XCTAssertEqual(writer.events.values.map(\.title), ["Sunday band · Keys, Bass"], "changed in place, and the 8th taken away")
        XCTAssertEqual(writer.saves, 3)

        let relaunched = CalendarSync(writer: writer, defaults: suite)
        XCTAssertTrue(relaunched.isOn)
        relaunched.turnOff()
        XCTAssertTrue(writer.events.isEmpty)
        XCTAssertFalse(CalendarSync(writer: writer, defaults: suite).isOn)
    }

    /// Intent (the Start over question and the privacy page: erasing this device leaves none of the person's choices behind): the switch
    /// goes back off and nothing of it is kept, the services still to come leave the calendar, and a past one stays as the person's record.
    func testErasingThisDeviceTurnsCalendarOffAndTakesAwayTheServicesToCome() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        let services = [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])]
        calendar.refresh(services: services, me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(writer.events.count, 2)

        calendar.forget(now: GroupDate.sunday(year: 2026, month: 11, day: 4))

        XCTAssertEqual(writer.events.values.map(\.start), [GroupDate.sunday(year: 2026, month: 11, day: 1)], "the service on 1 November has passed and stays")
        XCTAssertEqual(calendar.link, .off)
        XCTAssertNil(suite.object(forKey: "calendarOn"))
        XCTAssertNil(suite.object(forKey: "calendarWritten"))
        XCTAssertEqual(CalendarSync(writer: writer, defaults: suite).link, .off, "the next launch finds the switch off")
    }

    /// Intent: an erase while Calendar access is off cannot reach the events, so the ones still to come are owed and leave once access is
    /// back; nothing else of the switch is kept.
    func testErasingWithoutCalendarAccessTakesTheServicesToComeAwayOnceAccessIsBack() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        let services = [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])]
        calendar.refresh(services: services, me: "Daniel Bakker", team: "Sunday band", now: now)
        writer.hasAccess = false
        let afterTheFirst = GroupDate.sunday(year: 2026, month: 11, day: 4)

        calendar.forget(now: afterTheFirst)

        XCTAssertEqual(calendar.link, .removalOwed)
        XCTAssertNil(suite.object(forKey: "calendarOn"))
        let relaunched = CalendarSync(writer: writer, defaults: suite)
        XCTAssertEqual(relaunched.link, .removalOwed, "the owed removal outlives a relaunch")
        writer.hasAccess = true
        relaunched.refresh(services: [], me: "Daniel Bakker", team: "Sunday band", now: afterTheFirst)
        XCTAssertEqual(writer.events.values.map(\.start), [GroupDate.sunday(year: 2026, month: 11, day: 1)], "only the service still to come left")
        XCTAssertEqual(relaunched.link, .off)
        XCTAssertNil(suite.object(forKey: "calendarWritten"))
    }

    func testCalendarStaysOffWithTheReasonWhenAccessIsRefused() async {
        let writer = RecordingCalendar()
        writer.allows = false
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        XCTAssertFalse(calendar.isOn)
        XCTAssertEqual(calendar.link, .refused)
        XCTAssertNotNil(calendar.problem)
    }

    /// Intent (PLS-400 candidate 7): opening another group must not remove the first group's events, which may hold alerts or notes the
    /// person added; every group's services are wanted at once.
    func testEveryGroupsServicesStayInTheCalendarWhenAnotherGroupIsOpened() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        let first = CalendarGroup(services: [sunday(1, ["Keys": "Daniel Bakker"])], team: "Morning band")
        let second = CalendarGroup(services: [sunday(8, ["Bass": "Daniel Bakker"])], team: "Youth band")
        calendar.refresh(groups: [first], me: "Daniel Bakker", now: now)
        let firstEvent = writer.events.keys.first
        calendar.refresh(groups: [first, second], me: "Daniel Bakker", now: now)
        XCTAssertEqual(writer.events.values.map(\.title).sorted(), ["Morning band · Keys", "Youth band · Bass"])
        XCTAssertNotNil(firstEvent.flatMap { writer.events[$0] }, "the first group's event is kept, not removed and written again")
        XCTAssertEqual(writer.saves, 2)
    }

    func testRefusingAccessAgainDoesNotForgetEventsOwedForRemoval() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        writer.hasAccess = false
        calendar.turnOff()
        XCTAssertEqual(calendar.link, .removalOwed)
        writer.allows = false
        await calendar.turnOn()
        XCTAssertEqual(calendar.link, .removalOwed, "the owed removal is not forgotten")
        writer.hasAccess = true
        calendar.refresh(services: [], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertTrue(writer.events.isEmpty)
    }

    func testFailedWriteMessageClearsOnceEveryWriteSucceeds() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        let services = [sunday(1, ["Keys": "Daniel Bakker"])]
        writer.failing = true
        calendar.refresh(services: services, me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(calendar.problem, "Could not write to your calendar.")
        writer.failing = false
        calendar.refresh(services: services, me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertNil(calendar.problem)
        XCTAssertEqual(writer.events.count, 1)
    }

    func testTakingCalendarAccessAwayShowsOffAndWritesNothingMoreUntilAllowedAgain() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(calendar.link, .on)
        writer.hasAccess = false
        calendar.refresh(
            services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(calendar.link, .blocked)
        XCTAssertFalse(calendar.isOn, "the switch no longer reads On")
        XCTAssertNotNil(calendar.problem)
        XCTAssertEqual(writer.saves, 1)
        writer.hasAccess = true
        calendar.refresh(
            services: [sunday(1, ["Keys": "Daniel Bakker"]), sunday(8, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(calendar.link, .on)
        XCTAssertNil(calendar.problem)
        XCTAssertEqual(writer.events.count, 2, "the first event was updated in place, not copied")
    }

    func testTurningItOffWithoutAccessRemovesTheEventsOnceAccessIsBack() async {
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        calendar.refresh(services: [sunday(1, ["Keys": "Daniel Bakker"])], me: "Daniel Bakker", team: "Sunday band", now: now)
        writer.hasAccess = false
        calendar.turnOff()
        XCTAssertEqual(calendar.link, .removalOwed)
        XCTAssertEqual(writer.events.count, 1)
        writer.hasAccess = true
        calendar.refresh(services: [], me: "Daniel Bakker", team: "Sunday band", now: now)
        XCTAssertEqual(calendar.link, .off)
        XCTAssertTrue(writer.events.isEmpty)
    }

    // MARK: Calendar, once the person has gone

    /// A member of a church on the server with Calendar on, in the live test server's answer shapes (as in `AccountTests` and
    /// `SyncTests`). Their team is not named like the sample team, so a real event and a sample one cannot be mistaken.
    private func signedInWithCalendarOn(name: String) async -> (Store, AccountModel, CalendarSync, RecordingCalendar) {
        let userID = "3FB299AB-4019-42AF-B2B2-5CA463ED2D9A"
        let churchID = "E982D215-C45E-4CA3-89E8-7E19F253B3B7"
        let teamID = "3B0481C8-C4FA-45E4-A5F3-32083E14130E"
        let user = #"{"ageConfirmed16":true,"displayName":"\#(name)","id":"\#(userID)"}"#
        let sunday =
            #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[{"userID":"\#(userID)","roleName":"Keys"}],"teamID":"\#(teamID)","id":"14F4D73A-BD66-42E5-A0E4-0F10380D4F0E","title":"","serviceAt":"2036-11-09T09:00:00Z","scriptNote":"","publishedAt":"2026-10-30T10:56:00Z","songs":[]}"#
        StubServer.routes = [
            "POST auth/test": (200, #"{"user":\#(user),"token":"tok"}"#),
            "GET me": (200, user),
            "GET churches": (200, #"[{"name":"Grace Chapel","id":"\#(churchID)","role":"member","country":"NL"}]"#),
            "GET churches/\(churchID)/members": (200, #"[{"teamIDs":["\#(teamID)"],"role":"member","displayName":"\#(name)","userID":"\#(userID)"}]"#),
            "GET churches/\(churchID)/teams": (200, #"[{"name":"Morning band","archived":false,"memberIDs":["\#(userID)"],"id":"\#(teamID)"}]"#),
            "GET churches/\(churchID)/changes": (
                200, #"{"notes":[],"serverTime":"2026-10-30T10:55:54Z","prefs":[],"sundays":[\#(sunday)],"readyMarks":[],"songs":[]}"#
            ),
            "GET churches/\(churchID)/sundays": (200, "[\(sunday)]"),
            "GET starter-songs": (200, "[]"),
            "GET churches/\(churchID)/teams/\(teamID)/posts": (200, "[]"),
            "GET blocks": (200, "[]"),
            "POST churches/\(churchID)/leave": (204, ""),
            "DELETE me": (204, ""),
        ]
        let store = Store(directory: dir)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubServer.self]
        let account = AccountModel(
            store: store, storage: MemorySessionStorage(token: nil), baseURL: URL(string: "https://pe.test")!, session: URLSession(configuration: config))
        await account.signInForTest(id: "person", name: name)
        let writer = RecordingCalendar()
        let calendar = CalendarSync(writer: writer, defaults: suite)
        await calendar.turnOn()
        return (store, account, calendar, writer)
    }

    /// Intent (PREB-29): "After Delete my account, Sign out or leaving a church, Add my services to Calendar never writes the sample
    /// church's Sundays to the person's real calendar." The sample schedule ends on 22 November 2026, so these tests keep `now` before it.
    func testDeletingTheAccountTakesTheRealSundayAwayAndWritesNoSampleSundays() async {
        let (store, account, calendar, writer) = await signedInWithCalendarOn(name: "Jonas Meijer")
        await SyncEngine(store: store, account: account).syncNow()
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events.values.map(\.title), ["Morning band · Keys"], "while signed in the real Sunday is written")
        let deleted = await account.deleteAccount()
        XCTAssertTrue(deleted)
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events, [:])
    }

    func testSigningOutBeforeTheFirstSyncRoundWritesNoSampleSundays() async {
        let (store, account, calendar, writer) = await signedInWithCalendarOn(name: "Jonas Meijer")
        account.signOut()
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events, [:])
    }

    /// The sample leader's name is the one a person can share with the sample schedule's parts once they have left.
    func testLeavingAChurchTakesTheRealSundayAwayAndWritesNoSampleSundays() async {
        let (store, account, calendar, writer) = await signedInWithCalendarOn(name: "Anna Visser")
        await SyncEngine(store: store, account: account).syncNow()
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events.values.map(\.title), ["Morning band · Keys"], "while in the church the real Sunday is written")
        let left = await account.leaveChurch()
        XCTAssertTrue(left, account.failure ?? "")
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events, [:])
    }

    func testTheServerSayingThePersonHasNoChurchWritesNoSampleSundays() async {
        let (store, account, calendar, writer) = await signedInWithCalendarOn(name: "Anna Visser")
        StubServer.routes["GET churches"] = (200, "[]")
        await account.restore()
        XCTAssertNil(store.identity, "first run shows")
        calendar.refresh(from: store, now: now)
        XCTAssertEqual(writer.events, [:])
    }

    /// The real calendar on the simulator, when it was allowed first: `xcrun simctl privacy <device> grant calendar com.rojcarranza.praiselineup`.
    func testTheRealCalendarGetsTheEventAndTheRotaChangeUpdatesIt() async throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw XCTSkip("Calendar access was not granted to the app.") }
        let team = "Sunday band \(UUID().uuidString.prefix(6))"
        let calendar = CalendarSync(writer: EventKitCalendar(), defaults: suite)
        await calendar.turnOn()
        let start = Date().addingTimeInterval(3 * 86_400)
        func service(_ roles: [String: PersonKey]) -> GroupDate { GroupDate(id: "live", date: start, assignments: roles) }
        func found() -> [EKEvent] {
            let store = EKEventStore()
            return store.events(
                matching: store.predicateForEvents(withStart: start.addingTimeInterval(-3600), end: start.addingTimeInterval(7200), calendars: nil)
            ).filter { $0.title.hasPrefix(team) }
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
