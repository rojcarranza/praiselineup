import SwiftUI
import UserNotifications

/// The daily practice reminder (Today's practice, PRD 6.2): a notification made on this device at the time the person picked, naming the songs
/// Today's practice picks for that day. It is off until the person turns it on in Settings > Notifications, and never comes while stage mode
/// runs or in the 3 hours before a date. The next week's reminders are planned at once and planned again whenever what they name changes.
enum PracticeReminder {
    static let idPrefix = "practice-reminder-"
    /// A week of reminders: the app opened once a week keeps them coming.
    static let daysAhead = 7
    /// No reminder this close before a date: the person is getting ready to play, not practising.
    static let quietBeforeDate: TimeInterval = 3 * 60 * 60
    /// What a reminder's `userInfo` names, so a tap opens the first tab like a push of a kind this build does not know.
    static let kind = "practice"

    struct Planned: Equatable {
        var id: String
        /// When it comes, as this device's clock reads it.
        var fire: DateComponents
        var body: String
    }

    /// The reminders for the next `daysAhead` days from `now`. A day is left out when its time has passed, when stage mode runs now (today's,
    /// planned again when stage mode ends), when its time is in the 3 hours before one of `dates`, when the date the songs come from has
    /// begun by then, or when there is no song to name.
    static func plan(
        now: Date, minutes: Int, target: PracticeTarget?, dates: [Date], log: PracticeLog, stageRunning: Bool,
        timeZone: TimeZone = .current
    ) -> [Planned] {
        guard let target else { return [] }
        let calendar = PracticeDay.gregorian(timeZone)
        let today = PracticeDay(now, timeZone: timeZone)
        let ids = target.songs.map(\.id)
        return (0..<daysAhead).compactMap { offset -> Planned? in
            let day = today.adding(days: offset, timeZone: timeZone)
            guard !(offset == 0 && stageRunning) else { return nil }
            var parts = calendar.dateComponents([.year, .month, .day], from: day.noon(timeZone: timeZone))
            parts.hour = minutes / 60
            parts.minute = minutes % 60
            guard let fire = calendar.date(from: parts), fire > now else { return nil }
            guard !dates.contains(where: { fire >= $0.addingTimeInterval(-quietBeforeDate) && fire < $0 }) else { return nil }
            let daysLeft: Int
            if case .date(_, _, let date) = target.source {
                guard fire < date else { return nil }
                daysLeft = TodaysPractice.daysLeft(today: day, dateDay: PracticeDay(date, timeZone: timeZone))
            } else {
                daysLeft = 7
            }
            let songs = TodaysPractice.songs(from: ids, daysLeft: daysLeft, log: log, today: day)
            let titles = songs.compactMap { id in target.songs.first { $0.id == id }?.title }
            guard !titles.isEmpty else { return nil }
            return Planned(id: idPrefix + day.key, fire: parts, body: ListFormatter.localizedString(byJoining: titles))
        }
    }

    /// Puts `planned` in the system's place of this app's practice reminders, removing any planned before.
    static func replace(with planned: [Planned], center: UNUserNotificationCenter = .current()) async {
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for reminder in planned {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Today's practice")
            content.body = reminder.body
            content.sound = .default
            content.userInfo = ["kind": kind]
            let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.fire, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }
}

/// Keeps the planned practice reminders in step with the practice log, the songs, the dates, the person's choices and stage mode.
private struct SchedulesPracticeReminder: ViewModifier {
    @Environment(ChurchStore.self) private var store
    @Environment(PracticeModel.self) private var practice
    @Environment(PushModel.self) private var push
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let on = practice.reminderOn && store.practiceTodayOn && push.access == .allowed
        let planned =
            on
            ? PracticeReminder.plan(
                now: PLClock.now, minutes: practice.reminderMinutes, target: store.practiceTarget(), dates: dates,
                log: practice.log, stageRunning: push.holdsStage) : []
        // The phase is in the key so a return to the app plans again from the new day.
        content.task(id: Key(planned: planned, phase: scenePhase)) {
            await PracticeReminder.replace(with: planned)
        }
    }

    /// Every date this person may be playing at: each group's coming dates, and the open group's own schedule.
    private var dates: [Date] {
        store.lineupDates().map(\.date.date) + (store.isJustMe || !store.hasPlannedDate ? [] : store.services.map(\.date))
    }

    private struct Key: Equatable {
        var planned: [PracticeReminder.Planned]
        var phase: ScenePhase
    }
}

extension View {
    func schedulesPracticeReminder() -> some View { modifier(SchedulesPracticeReminder()) }
}
