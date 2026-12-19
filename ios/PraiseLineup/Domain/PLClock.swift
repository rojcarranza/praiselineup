import Foundation

/// The date the app's calendar logic reads (what is coming, what is past, seeded Sundays and gigs). It is the device's clock, except in a
/// Debug build run by a UI test, where it starts at a fixed Wednesday and runs on from there: a test that seeds "next Friday" or "this
/// Sunday" then sees the same dates on a weekend, at a month's end or on any other day (PLS-828).
///
/// A UI test's launch is one with `-plResetStore` or `-plRoute`, as the app already counts it for diagnostics (a unit test's host app has
/// neither). A launch signed in to a server (`-plTestSignIn`) keeps the real clock, since the server stamps its own dates from the real one.
enum PLClock {
    /// Wednesday 11 November 2026 at 09:00 in this device's time zone: mid-month, in the middle of the working day, not a weekend, not near
    /// a month's end or a day's turn. Gregorian whatever calendar the phone shows: a Japanese or Buddhist phone would read 2026 as its own year.
    static let testDay: Date = {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = Calendar.current.timeZone
        return gregorian.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 9, minute: 0))!
    }()

    /// The pinned start, nil when the device's clock is in use.
    private static let pinned: (start: Date, uptime: TimeInterval)? = {
        #if DEBUG
            guard LaunchState.resetsStore || LaunchRoute.isRouted, LaunchState.testSignIn == nil else { return nil }
            return (testDay, ProcessInfo.processInfo.systemUptime)
        #else
            return nil
        #endif
    }()

    static var now: Date {
        guard let pinned else { return Date() }
        return pinned.start.addingTimeInterval(ProcessInfo.processInfo.systemUptime - pinned.uptime)
    }
}
