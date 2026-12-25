import Domain
import Foundation

/// What a practice-started signal says about when practice happens (PLS-751 part 1): the kind of group open, and how many days are left
/// until the person's next date in any group. Fixed words only, so a count can never carry a name, a title or a date.
struct AnalyticsPracticeContext: Equatable, Sendable {
    var group: AnalyticsGroup
    var nextDate: AnalyticsNextDate
}

/// `justMe` when no group is open: a Just me player, or someone signed in who is in no group.
enum AnalyticsGroup: String, CaseIterable, Sendable { case justMe, band, church }

/// Whole calendar days from today to the next date: `none` when there is no coming date, `0` on the day itself.
enum AnalyticsNextDate: String, CaseIterable, Sendable {
    case none
    case today = "0"
    case tomorrow = "1"
    case twoOrThree = "2-3"
    case later = "4+"

    init(days: Int?) {
        switch days {
        case nil: self = .none
        case let d? where d <= 0: self = .today
        case 1: self = .tomorrow
        case 2, 3: self = .twoOrThree
        default: self = .later
        }
    }
}

extension Store {
    func practiceContext(now: Date = PLClock.now) -> AnalyticsPracticeContext {
        let group: AnalyticsGroup =
            switch state.account?.church?.kind {
            case .band: .band
            case .church: .church
            case nil: .justMe
            }
        let next = isJustMe ? nil : lineupDates(now: now).first?.date.date
        let calendar = Calendar.current
        let days = next.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: $0)).day }
        return AnalyticsPracticeContext(group: group, nextDate: AnalyticsNextDate(days: days))
    }

    func countPracticeStart(_ tool: AnalyticsPractice) {
        Analytics.shared.signal(.practiceStarted(tool, practiceContext()))
    }
}
