import Foundation
import Observation

/// This person's practice on this device (Today's practice, PRD 6.2): the practice log, their weekly goal and their daily reminder. All of it
/// stays in this device's settings, is never sent to the server or the group, and goes with Start over (`DeviceErase`) or once somebody else
/// signs in (`handOver`).
@Observable @MainActor
public final class PracticeModel {
    private static let logKey = "practiceLog"
    private static let goalKey = "practiceWeeklyGoal"
    private static let reminderKey = "practiceReminderOn"
    private static let reminderTimeKey = "practiceReminderMinutes"
    private static let ownerKey = "practiceOwner"
    /// 18:00, after school or work and before the evening: a time the person changes in Settings > Notifications.
    public static let defaultReminderMinutes = 18 * 60

    private let defaults: UserDefaults
    public private(set) var log: PracticeLog
    public private(set) var weeklyGoal: Int
    /// The daily reminder: off until the person turns it on.
    public private(set) var reminderOn: Bool
    /// When the reminder comes, in minutes after midnight on this device's clock.
    public private(set) var reminderMinutes: Int

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        log = defaults.data(forKey: Self.logKey).flatMap { try? JSONDecoder().decode(PracticeLog.self, from: $0) } ?? PracticeLog()
        let goal = defaults.integer(forKey: Self.goalKey)
        weeklyGoal = TodaysPractice.goalRange.contains(goal) ? goal : TodaysPractice.defaultGoal
        reminderOn = defaults.bool(forKey: Self.reminderKey)
        reminderMinutes = (defaults.object(forKey: Self.reminderTimeKey) as? Int).map { min(max($0, 0), 24 * 60 - 1) } ?? Self.defaultReminderMinutes
    }

    public func send(_ event: PracticeLog.Event) {
        let next = log.after(event)
        guard next != log else { return }
        log = next
        do {
            defaults.set(try JSONEncoder().encode(log), forKey: Self.logKey)
        } catch {
            PLLog.practice.error("The practice log could not be encoded, so it was not saved: \(PLLog.describe(error), privacy: .public)")
        }
    }

    public func setWeeklyGoal(_ goal: Int) {
        weeklyGoal = min(max(goal, TodaysPractice.goalRange.lowerBound), TodaysPractice.goalRange.upperBound)
        defaults.set(weeklyGoal, forKey: Self.goalKey)
    }

    public func setReminder(on: Bool) {
        reminderOn = on
        defaults.set(on, forKey: Self.reminderKey)
    }

    public func setReminderMinutes(_ minutes: Int) {
        reminderMinutes = min(max(minutes, 0), 24 * 60 - 1)
        defaults.set(reminderMinutes, forKey: Self.reminderTimeKey)
    }

    /// `person` signed in here. Another person's practice leaves first, their goal and reminder with it. Practice kept while nobody had signed
    /// in, or before this device noted whose it is, becomes `person`'s.
    public func handOver(to person: UUID) {
        let owner = defaults.string(forKey: Self.ownerKey)
        guard owner != person.uuidString else { return }
        // Forgotten before the new name is written: an app that stops in between must not find the old days under the new person.
        if owner != nil { forget() }
        defaults.set(person.uuidString, forKey: Self.ownerKey)
    }

    /// This device is erased, or goes to another person: no practice, the default goal and no reminder, as on a new install.
    public func forget() {
        log = PracticeLog()
        weeklyGoal = TodaysPractice.defaultGoal
        reminderOn = false
        reminderMinutes = Self.defaultReminderMinutes
        for key in [Self.logKey, Self.goalKey, Self.reminderKey, Self.reminderTimeKey, Self.ownerKey] { defaults.removeObject(forKey: key) }
    }
}
