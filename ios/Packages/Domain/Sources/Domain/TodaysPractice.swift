import Foundation

/// Today's practice (PRD 6.2): the first tab's small card with one or two songs to practise today, spread over the days before the next date,
/// and this week's practice days against the person's own weekly goal.
public enum TodaysPractice: Sendable {
    /// Three days a week unless the person sets another goal: a goal most players keep, below the daily practice a streak would ask for.
    public static let defaultGoal = 3
    public static let goalRange = 1...7
    /// Today's songs are never more than two: the card is a small start, not a plan for the whole set.
    public static let mostSongs = 2

    /// The songs to practise today, from `candidates` in the order they are played: enough to reach every one of them in the `daysLeft`
    /// days before the date (at least one, at most `mostSongs`), the ones played longest ago first and a song never played before
    /// any played one. Only days before today count, so a song practised today stays on the card for the rest of the day.
    public static func songs(from candidates: [String], daysLeft: Int, log: PracticeLog, today: PracticeDay) -> [String] {
        guard !candidates.isEmpty else { return [] }
        let days = max(daysLeft, 1)
        let count = min(max((candidates.count + days - 1) / days, 1), mostSongs, candidates.count)
        let last = Dictionary(candidates.map { ($0, log.lastPractised($0, before: today)?.key ?? "") }, uniquingKeysWith: { a, _ in a })
        let ranked = candidates.enumerated().sorted { a, b in
            let la = last[a.element] ?? ""
            let lb = last[b.element] ?? ""
            return la != lb ? la < lb : a.offset < b.offset
        }
        var picked: [String] = []
        for (_, id) in ranked where !picked.contains(id) && picked.count < count { picked.append(id) }
        return picked
    }

    /// The days left to practise before a date on `dateDay`: today up to the day before it, and today alone on the day itself.
    public static func daysLeft(today: PracticeDay, dateDay: PracticeDay) -> Int { max(today.days(to: dateDay), 1) }

    /// The days of the week holding `today`, starting on the first weekday of the person's region (Monday in most of Europe, Sunday in the US).
    public static func week(of today: PracticeDay, firstWeekday: Int = Calendar.current.firstWeekday) -> [PracticeDay] {
        let weekday = PracticeDay.gregorian(.current).component(.weekday, from: today.noon())
        let start = today.adding(days: -((weekday - firstWeekday + 7) % 7))
        return (0..<7).map { start.adding(days: $0) }
    }

    /// How many days of `week` hold practice.
    public static func practisedDays(in week: [PracticeDay], log: PracticeLog) -> Int { week.filter(log.isPractiseDay).count }
}

/// What the card practises toward: the next date's songs not yet marked Ready, or, with no date coming, the songs the person marked Learning,
/// else their own setlist.
public struct PracticeTarget: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        /// The next date: its group, its id (a song opens as that date's setlist plays it) and when it is.
        case date(group: UUID?, id: String, date: Date)
        /// No date: the songs this person marked Learning (song progress marks).
        case learning
        /// No date and no song marked Learning: this person's own setlist.
        case setlist
    }

    public var source: Source
    /// The songs still to practise, in the order they are played.
    public var songs: [Song]
    /// The date's whole setlist, to say when every song is ready.
    public var total: Int

    public var dateID: String? { if case .date(_, let id, _) = source { id } else { nil } }

    public init(source: Source, songs: [Song], total: Int) {
        self.source = source
        self.songs = songs
        self.total = total
    }
}
