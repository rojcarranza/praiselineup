import Foundation

/// The practice this person did, kept on this device only and never sent (PRD 6.2, Today's practice): for each day, the seconds the click,
/// the band or a loop played on each song. A song counts as practised on a day once it played for `practisedSeconds` that day, and a day
/// counts once any song did. Song progress reads it where it is built.
///
/// `seconds` is the one value; it is `private(set)`, so only `after(_:)` moves it.
struct PracticeLog: Codable, Equatable {
    /// Two minutes of playing on one song in one day: enough to be real practice, more than a quick check of a tempo.
    static let practisedSeconds = 120
    /// Days kept: the weeks the card shows and the days a song was last played, with room to spare. Older days are dropped on each move.
    static let keptDays = 120

    /// Day ("2026-11-11", `PracticeDay`) to song id to seconds played.
    private(set) var seconds: [String: [String: Int]] = [:]

    enum Event: Equatable {
        /// The click, band or loop played on `song` for `seconds` more, on `day`.
        case played(song: String, seconds: Int, day: PracticeDay)
    }

    func after(_ event: Event) -> PracticeLog {
        var next = self
        switch event {
        case .played(let song, let added, let day):
            guard added > 0 else { return self }
            next.seconds[day.key, default: [:]][song, default: 0] += added
            next.seconds = next.seconds.filter { $0.key >= day.adding(days: -Self.keptDays).key }
        }
        return next
    }

    func practised(_ song: String, on day: PracticeDay) -> Bool { (seconds[day.key]?[song] ?? 0) >= Self.practisedSeconds }

    func isPractiseDay(_ day: PracticeDay) -> Bool { seconds[day.key]?.values.contains { $0 >= Self.practisedSeconds } == true }

    /// The last day before `day` this song was practised, nil when it never was in the kept days.
    func lastPractised(_ song: String, before day: PracticeDay) -> PracticeDay? {
        seconds.filter { $0.key < day.key && ($0.value[song] ?? 0) >= Self.practisedSeconds }.keys.max().flatMap(PracticeDay.init(key:))
    }
}

/// One calendar day in this device's time zone, as the practice log keys it: "2026-11-11" in the gregorian calendar, whatever calendar
/// the phone shows. Kept as text so a day stays the day it was when the phone later moves to another time zone.
struct PracticeDay: Hashable, Comparable, Codable {
    let key: String

    init(_ date: Date, timeZone: TimeZone = .current) {
        let parts = Self.gregorian(timeZone).dateComponents([.year, .month, .day], from: date)
        key = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    init?(key: String) {
        guard Self.noon(of: key, timeZone: .current) != nil else { return nil }
        self.key = key
    }

    static func < (a: PracticeDay, b: PracticeDay) -> Bool { a.key < b.key }

    /// Noon of the day in this time zone: a day's move or its place in a week reads from there, clear of a clock change at night.
    func noon(timeZone: TimeZone = .current) -> Date { Self.noon(of: key, timeZone: timeZone) ?? Date(timeIntervalSince1970: 0) }

    func adding(days: Int, timeZone: TimeZone = .current) -> PracticeDay {
        let moved = Self.gregorian(timeZone).date(byAdding: .day, value: days, to: noon(timeZone: timeZone)) ?? noon(timeZone: timeZone)
        return PracticeDay(moved, timeZone: timeZone)
    }

    /// Whole days from this day to `other`: 0 for the same day, 1 for the next.
    func days(to other: PracticeDay, timeZone: TimeZone = .current) -> Int {
        Self.gregorian(timeZone).dateComponents([.day], from: noon(timeZone: timeZone), to: other.noon(timeZone: timeZone)).day ?? 0
    }

    static func gregorian(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    private static func noon(of key: String, timeZone: TimeZone) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian(timeZone).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}
