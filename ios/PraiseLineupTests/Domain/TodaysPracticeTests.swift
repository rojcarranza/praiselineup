import UserNotifications
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-751's approved plan, part Today's practice): the first tab shows one or two songs to practise today, spread over the days left
/// so every song of the next date not yet marked Ready gets its turn (with no date, the songs marked Learning, else the own setlist); this week's practice days
/// against a weekly goal the person sets (default 3; weeks start on the region's first weekday); the app logs practice on the device by itself
/// when the click, band or loop plays on a song for at least 2 minutes; an optional daily reminder names today's songs and never comes while
/// stage mode runs or in the 3 hours before a date.
@MainActor
final class TodaysPracticeTests: XCTestCase {
    private let zone = TimeZone(identifier: "Europe/Amsterdam")!
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-todays-practice-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func day(_ key: String) -> PracticeDay { PracticeDay(key: key)! }

    private func at(_ key: String, _ hour: Int, _ minute: Int = 0) -> Date {
        let parts = key.split(separator: "-").map { Int($0)! }
        return PracticeDay.gregorian(zone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute))!
    }

    private func song(_ id: String, _ title: String) -> Song {
        Song(id: id, title: title, artist: "Traditional", key: "G", time: "4/4", bpm: 80, chordPro: "[G]La")
    }

    // MARK: The practice log

    func testASongCountsOnceItPlayedForTwoMinutesThatDay() {
        let wednesday = day("2026-11-11")
        var log = PracticeLog()
        for _ in 0..<7 { log = log.after(.played(song: "amazing-grace", seconds: 15, day: wednesday)) }
        XCTAssertFalse(log.practised("amazing-grace", on: wednesday), "105 seconds is not yet practice")
        XCTAssertFalse(log.isPractiseDay(wednesday))
        log = log.after(.played(song: "amazing-grace", seconds: 15, day: wednesday))
        XCTAssertTrue(log.practised("amazing-grace", on: wednesday), "120 seconds in pieces is")
        XCTAssertTrue(log.isPractiseDay(wednesday))
        XCTAssertFalse(log.isPractiseDay(day("2026-11-12")), "the next day starts from nothing")

        let other = PracticeLog().after(.played(song: "be-thou", seconds: 60, day: wednesday)).after(.played(song: "abide", seconds: 60, day: wednesday))
        XCTAssertFalse(other.isPractiseDay(wednesday), "two minutes over two songs is not two minutes on a song")
    }

    func testTheLogIsKeptOnTheDeviceAndStartOverErasesIt() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "pl-practice-\(UUID().uuidString)"))
        let model = PracticeModel(defaults: defaults)
        XCTAssertEqual(model.weeklyGoal, 3, "the goal starts at three days")
        XCTAssertFalse(model.reminderOn, "the reminder is off until the person turns it on")
        model.send(.played(song: "abide", seconds: 120, day: day("2026-11-11")))
        model.setWeeklyGoal(5)
        model.setReminder(on: true)
        let reopened = PracticeModel(defaults: defaults)
        XCTAssertTrue(reopened.log.isPractiseDay(day("2026-11-11")))
        XCTAssertEqual(reopened.weeklyGoal, 5)
        XCTAssertTrue(reopened.reminderOn)

        reopened.forget()
        let erased = PracticeModel(defaults: defaults)
        XCTAssertFalse(erased.log.isPractiseDay(day("2026-11-11")))
        XCTAssertEqual(erased.weeklyGoal, 3)
        XCTAssertFalse(erased.reminderOn)
    }

    // MARK: Today's songs

    func testTodaysSongsSpreadTheSongsLeftOverTheDaysLeft() {
        let songs = ["a", "b", "c", "d", "e"]
        let today = day("2026-11-11")
        XCTAssertEqual(TodaysPractice.songs(from: songs, daysLeft: 4, log: PracticeLog(), today: today), ["a", "b"], "five songs in four days: two today")
        XCTAssertEqual(TodaysPractice.songs(from: ["a", "b"], daysLeft: 4, log: PracticeLog(), today: today), ["a"], "two songs in four days: one")
        XCTAssertEqual(TodaysPractice.songs(from: songs, daysLeft: 1, log: PracticeLog(), today: today), ["a", "b"], "never more than two")
        XCTAssertEqual(TodaysPractice.daysLeft(today: today, dateDay: day("2026-11-15")), 4, "Wednesday to Sunday: Wednesday to Saturday")
        XCTAssertEqual(TodaysPractice.daysLeft(today: today, dateDay: today), 1, "the day itself")
    }

    func testTheSongsPlayedLongestAgoComeFirstAndTodaysStayAllDay() {
        let log = PracticeLog()
            .after(.played(song: "a", seconds: 120, day: day("2026-11-10")))
            .after(.played(song: "b", seconds: 120, day: day("2026-11-09")))
        let picked = TodaysPractice.songs(from: ["a", "b", "c"], daysLeft: 2, log: log, today: day("2026-11-11"))
        XCTAssertEqual(picked, ["c", "b"], "never played first, then the one played on Monday before Tuesday's")
        let after = log.after(.played(song: "c", seconds: 120, day: day("2026-11-11")))
        XCTAssertEqual(
            TodaysPractice.songs(from: ["a", "b", "c"], daysLeft: 2, log: after, today: day("2026-11-11")), ["c", "b"],
            "playing a song today does not swap it off the card")
    }

    func testTheWeekStartsOnTheRegionsFirstWeekday() {
        let wednesday = day("2026-11-11")
        XCTAssertEqual(TodaysPractice.week(of: wednesday, firstWeekday: 2).map(\.key).first, "2026-11-09", "Monday in most of Europe")
        XCTAssertEqual(
            TodaysPractice.week(of: wednesday, firstWeekday: 1).map(\.key),
            ["2026-11-08", "2026-11-09", "2026-11-10", "2026-11-11", "2026-11-12", "2026-11-13", "2026-11-14"])
        let log = PracticeLog()
            .after(.played(song: "a", seconds: 120, day: day("2026-11-08")))
            .after(.played(song: "a", seconds: 120, day: day("2026-11-10")))
        XCTAssertEqual(
            TodaysPractice.practisedDays(in: TodaysPractice.week(of: wednesday, firstWeekday: 2), log: log), 1, "Sunday 8 belongs to last week there")
        XCTAssertEqual(TodaysPractice.practisedDays(in: TodaysPractice.week(of: wednesday, firstWeekday: 1), log: log), 2)
    }

    // MARK: What the card practises toward

    func testTheNextDatesSongsNotYetReadyOrWithNoDateTheLearningSongsThenTheOwnSetlist() {
        let church = Store(directory: dir)
        let lineup = church.lineup
        XCTAssertFalse(lineup.isEmpty, "the sample church has a setlist this Sunday")
        church.setReady(true, for: lineup[0].id)
        let target = church.practiceTarget()
        XCTAssertEqual(target?.dateID, church.nextDate.id)
        XCTAssertEqual(target?.songs.map(\.id), lineup.dropFirst().map(\.id), "the ready song is left out, the rest keep their order")
        XCTAssertEqual(target?.total, lineup.count)

        let justMe = Store(directory: dir.appendingPathComponent("me", isDirectory: true))
        justMe.startJustMe()
        XCTAssertNil(justMe.practiceTarget(), "no date and an empty setlist: nothing to practise from")
        _ = justMe.add(song("own-1", "Morning Song"))
        justMe.saveSetlist(PersonalSetlist(name: "Sunday", songIDs: ["own-1"]))
        XCTAssertEqual(justMe.practiceTarget()?.source, .setlist)
        XCTAssertEqual(justMe.practiceTarget()?.songs.map(\.title), ["Morning Song"])

        _ = justMe.add(song("own-2", "Evening Song"))
        justMe.setProgress(.learning, for: "own-2")
        XCTAssertEqual(justMe.practiceTarget()?.source, .learning, "the songs marked Learning come before the setlist")
        XCTAssertEqual(justMe.practiceTarget()?.songs.map(\.title), ["Evening Song"])
    }

    func testSeveralGroupsPractiseForTheNextDateWhoseSongsThisDeviceKnows() throws {
        let store = Store(directory: dir.appendingPathComponent("groups", isDirectory: true))
        let now = at("2026-11-11", 9)
        store.seedTwoGroups(now: now)
        XCTAssertEqual(store.lineupDates(now: now).first?.date.id, "gig-1", "The Wanderers' gig comes first")
        XCTAssertNil(store.practiceTarget(now: now), "no date with known songs and no setlist: no card")
        let faithfulness = try XCTUnwrap(store.songs.first { $0.title == "Great Is Thy Faithfulness" })
        store.saveLineup(Lineup(entries: [LineupEntry(songID: faithfulness.id)]), for: "sun-1")
        let target = store.practiceTarget(now: now)
        XCTAssertEqual(target?.dateID, "sun-1", "the gig's songs are only a count on this device, so New Life's Sunday is next")
        XCTAssertEqual(target?.songs.map(\.title), ["Great Is Thy Faithfulness"])
    }

    // MARK: The reminder

    private func target(dateAt date: Date) -> PracticeTarget {
        PracticeTarget(
            source: .date(group: nil, id: "sun", date: date), songs: [song("a", "Be Thou My Vision"), song("b", "It Is Well with My Soul")], total: 2)
    }

    func testTheReminderNamesTodaysSongsAtTheChosenTimeUntilTheDate() {
        let sunday = at("2026-11-15", 10)
        let planned = PracticeReminder.plan(
            now: at("2026-11-11", 9), minutes: 18 * 60, target: target(dateAt: sunday), dates: [sunday],
            log: PracticeLog(), stageRunning: false, timeZone: zone)
        XCTAssertEqual(
            planned.map(\.id),
            [
                "practice-reminder-2026-11-11", "practice-reminder-2026-11-12", "practice-reminder-2026-11-13",
                "practice-reminder-2026-11-14",
            ], "Wednesday to Saturday; Sunday's 18:00 is after the date")
        XCTAssertEqual(planned.first?.fire.hour, 18)
        XCTAssertEqual(planned.first?.fire.minute, 0)
        XCTAssertEqual(planned.first?.body, "Be Thou My Vision", "two songs in four days: one a day, named")
        XCTAssertTrue(
            PracticeReminder.plan(
                now: at("2026-11-11", 9), minutes: 18 * 60, target: nil, dates: [], log: PracticeLog(),
                stageRunning: false, timeZone: zone
            ).isEmpty, "nothing to practise: no reminder")
    }

    func testNoReminderInTheThreeHoursBeforeADateOrWhileStageModeRuns() {
        let saturdayEvening = at("2026-11-14", 20)
        let planned = PracticeReminder.plan(
            now: at("2026-11-11", 9), minutes: 18 * 60, target: target(dateAt: at("2026-11-15", 10)),
            dates: [saturdayEvening, at("2026-11-15", 10)], log: PracticeLog(), stageRunning: false, timeZone: zone)
        XCTAssertFalse(planned.map(\.id).contains("practice-reminder-2026-11-14"), "18:00 is within 3 hours of a 20:00 rehearsal")
        XCTAssertTrue(planned.map(\.id).contains("practice-reminder-2026-11-13"))

        let staging = PracticeReminder.plan(
            now: at("2026-11-11", 9), minutes: 18 * 60, target: target(dateAt: at("2026-11-15", 10)), dates: [],
            log: PracticeLog(), stageRunning: true, timeZone: zone)
        XCTAssertEqual(staging.map(\.id), [], "a set can run past midnight, so tomorrow's waits for its end too (issue #1558)")
    }

    /// Intent (PRD 6.6 rule 16, issue #1557): the 3 hours before a date are checked for the moment a reminder is planned at, so it comes at
    /// that moment on a phone that travelled since. Apple's own trigger answers when it comes, which it does for days to come only, so this
    /// test reads the real clock.
    func testAReminderComesAtTheMomentItWasPlannedForInAnotherTimeZone() throws {
        let hours = TimeZone.current.secondsFromGMT() / 3600
        let left = try XCTUnwrap(TimeZone(identifier: hours > 4 ? "America/New_York" : "Asia/Tokyo"), "a zone the phone is not in")
        let now = Date.now
        let songs = PracticeTarget(source: .learning, songs: [song("a", "Be Thou My Vision")], total: 1)
        let planned = PracticeReminder.plan(
            now: now, minutes: 18 * 60, target: songs, dates: [], log: PracticeLog(), stageRunning: false, timeZone: left)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = left
        let lastDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 6, to: now))
        let evening = try XCTUnwrap(calendar.date(bySettingHour: 18, minute: 0, second: 0, of: lastDay))
        let trigger = UNCalendarNotificationTrigger(dateMatching: try XCTUnwrap(planned.last).fire, repeats: false)
        XCTAssertEqual(trigger.nextTriggerDate(), evening)
    }

    func testATapOnTheReminderOpensTheFirstTab() {
        XCTAssertEqual(PushDestination(userInfo: ["kind": "practice"]), .section(.lineup), "Today's practice is on the first tab")
        XCTAssertEqual(PushDestination(userInfo: ["kind": "something-new"]), .section(.team), "a server kind this build does not know still opens Groups")
    }
}
