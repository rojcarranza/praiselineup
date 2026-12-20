import Foundation
import Observation
import os

/// This person's practice on this device (Today's practice, PRD 6.2): the practice log, their weekly goal and their daily reminder. All of it
/// stays in this device's settings, is never sent to the server or the group, and goes with Start over (`DeviceErase`).
@Observable @MainActor
final class PracticeModel {
    static let shared = PracticeModel()

    private static let logKey = "practiceLog"
    private static let goalKey = "practiceWeeklyGoal"
    private static let reminderKey = "practiceReminderOn"
    private static let reminderTimeKey = "practiceReminderMinutes"
    /// 18:00, after school or work and before the evening: a time the person changes in Settings > Notifications.
    static let defaultReminderMinutes = 18 * 60

    private let defaults: UserDefaults
    private(set) var log: PracticeLog
    private(set) var weeklyGoal: Int
    /// The daily reminder: off until the person turns it on.
    private(set) var reminderOn: Bool
    /// When the reminder comes, in minutes after midnight on this device's clock.
    private(set) var reminderMinutes: Int

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        log = defaults.data(forKey: Self.logKey).flatMap { try? JSONDecoder().decode(PracticeLog.self, from: $0) } ?? PracticeLog()
        let goal = defaults.integer(forKey: Self.goalKey)
        weeklyGoal = TodaysPractice.goalRange.contains(goal) ? goal : TodaysPractice.defaultGoal
        reminderOn = defaults.bool(forKey: Self.reminderKey)
        reminderMinutes = (defaults.object(forKey: Self.reminderTimeKey) as? Int).map { min(max($0, 0), 24 * 60 - 1) } ?? Self.defaultReminderMinutes
    }

    private static let diary = Logger(subsystem: "com.rojcarranza.praiselineup", category: "practice")

    func send(_ event: PracticeLog.Event) {
        let next = log.after(event)
        guard next != log else { return }
        log = next
        do {
            defaults.set(try JSONEncoder().encode(log), forKey: Self.logKey)
        } catch {
            Self.diary.error("The practice log could not be encoded, so it was not saved: \(StoreFile.describe(error), privacy: .public)")
        }
    }

    func setWeeklyGoal(_ goal: Int) {
        weeklyGoal = min(max(goal, TodaysPractice.goalRange.lowerBound), TodaysPractice.goalRange.upperBound)
        defaults.set(weeklyGoal, forKey: Self.goalKey)
    }

    func setReminder(on: Bool) {
        reminderOn = on
        defaults.set(on, forKey: Self.reminderKey)
    }

    func setReminderMinutes(_ minutes: Int) {
        reminderMinutes = min(max(minutes, 0), 24 * 60 - 1)
        defaults.set(reminderMinutes, forKey: Self.reminderTimeKey)
    }

    /// This device is erased: no practice, the default goal and no reminder, as on a new install.
    func forget() {
        log = PracticeLog()
        weeklyGoal = TodaysPractice.defaultGoal
        reminderOn = false
        reminderMinutes = Self.defaultReminderMinutes
        for key in [Self.logKey, Self.goalKey, Self.reminderKey, Self.reminderTimeKey] { defaults.removeObject(forKey: key) }
    }
}

extension LaunchState {
    /// `-plState practiceDays=<n>` marks the n days before today as practice days, and `played=<song id>` that song as played today, for the
    /// pictures and UI tests of Today's practice. Debug builds only.
    @MainActor func seedPractice(_ practice: PracticeModel) {
        #if DEBUG
            let today = PracticeDay(PLClock.now)
            for back in stride(from: Int(self["practiceDays"] ?? "") ?? 0, to: 0, by: -1) {
                practice.send(.played(song: "seeded-practice", seconds: PracticeLog.practisedSeconds, day: today.adding(days: -back)))
            }
            if let song = self["played"] { practice.send(.played(song: song, seconds: PracticeLog.practisedSeconds, day: today)) }
        #endif
    }
}
