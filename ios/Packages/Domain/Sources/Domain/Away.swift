import Foundation

/// Away dates (PLS-327): days a person cannot serve, marked ahead of time once for all their groups; the leaders of each group they
/// are in see them while they fill the rota. A range names days, not moments ("2026-12-24"), as the server keeps them, so a time
/// zone never moves one. Both days are part of it.
public struct AwayRange: Codable, Hashable, Identifiable, Comparable, Sendable {
    public var startsOn: String
    public var endsOn: String
    public var id: String { "\(startsOn)/\(endsOn)" }

    /// The server keeps at most this many ranges for a person, each at most this many days long.
    public static let maxRanges = 100
    public static let maxDays = 366

    /// The calendar the server's day names are written in, Gregorian whichever calendar the phone is set to, in the phone's time zone.
    public static var dayCalendar: Calendar { .gregorianHere }

    public init(startsOn: String, endsOn: String) {
        self.startsOn = startsOn
        self.endsOn = endsOn
    }

    /// The days from `first` to `last` where this phone is, in order whichever way round they come.
    public init(from first: Date, to last: Date, calendar: Calendar = AwayRange.dayCalendar) {
        let a = Self.day(first, calendar)
        let b = Self.day(last, calendar)
        self.init(startsOn: min(a, b), endsOn: max(a, b))
    }

    public static func < (a: AwayRange, b: AwayRange) -> Bool { (a.startsOn, a.endsOn) < (b.startsOn, b.endsOn) }

    /// The day `date` falls on in `calendar`, written YYYY-MM-DD.
    public static func day(_ date: Date, _ calendar: Calendar = AwayRange.dayCalendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Noon on the day in `calendar`, for a date picker; nil for words that are not a day.
    public static func date(_ day: String, _ calendar: Calendar = AwayRange.dayCalendar) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// Whether the day `date` falls on, where this phone is, is one of the range's days.
    public func contains(_ date: Date, calendar: Calendar = AwayRange.dayCalendar) -> Bool {
        let day = Self.day(date, calendar)
        return startsOn <= day && day <= endsOn
    }

    /// Whether the range's last day is before today.
    public func hasEnded(now: Date = PLClock.now, calendar: Calendar = AwayRange.dayCalendar) -> Bool { endsOn < Self.day(now, calendar) }

    /// How many days the range spans, both ends counted.
    public func days(calendar: Calendar = AwayRange.dayCalendar) -> Int {
        guard let first = Self.date(startsOn, calendar), let last = Self.date(endsOn, calendar) else { return 0 }
        return (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
    }

    /// "Sun 20 Dec – Sun 27 Dec", or "Thu 24 Dec" for one day, the way the schedule writes dates; the year joins a day not in this year.
    public func label(now: Date = PLClock.now, calendar: Calendar = AwayRange.dayCalendar) -> String {
        guard let first = Self.date(startsOn, calendar), let last = Self.date(endsOn, calendar) else { return "\(startsOn) – \(endsOn)" }
        let f = DateFormatter()
        f.locale = GroupDate.displayLocale
        f.timeZone = calendar.timeZone
        let thisYear = f.calendar.component(.year, from: now)
        func write(_ date: Date) -> String {
            f.dateFormat = f.calendar.component(.year, from: date) == thisYear ? "EEE d MMM" : "EEE d MMM yyyy"
            // Each day stays on one line, so a long range breaks after its dash and never inside a date.
            return f.string(from: date).replacingOccurrences(of: " ", with: "\u{00A0}")
        }
        return startsOn == endsOn ? write(first) : "\(write(first))\u{00A0}– \(write(last))"
    }
}

/// This person's own away dates on this device, kept with the person who marked them, so a phone another person signs in on never
/// shows or sends them. Before there is a group on the server (the sample church) `userID` is nil and they stay on this phone.
public struct MyAway: Codable, Equatable, Sendable {
    public var userID: UUID?
    public var ranges: [AwayRange] = []
    /// Changed here and not yet taken by the server, so the server's copy must not overwrite it.
    public var unsent: Bool?
    /// Holds only days added here before the server's list was ever read. The server takes a list whole, so these are never sent alone:
    /// they join its days at the first read. Never set together with `unsent`.
    public var unread: Bool?
    /// While a change waits: the list the changes are counted from (`counting(from:to:)`), so what they added and took off is known when they
    /// go. Nil on a list an older version left unsent, which then only adds days.
    public var heard: [AwayRange]?

    public init(userID: UUID? = nil, ranges: [AwayRange] = [], unsent: Bool? = nil, unread: Bool? = nil, heard: [AwayRange]? = nil) {
        self.userID = userID
        self.ranges = ranges
        self.unsent = unsent
        self.unread = unread
        self.heard = heard
    }
}
