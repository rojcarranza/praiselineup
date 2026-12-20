import XCTest

@testable import PraiseLineup

/// The UI tests' fixed date (PLS-828): a seed that follows the clock gave weekend and month-end days different Sundays.
final class PLClockTests: XCTestCase {
    func testPinnedDayReadsAsLocalWednesdayMorning() {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: PLClock.testDay)
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.weekday], [2026, 11, 11, 9, 0, 4])
    }

    func testPinnedDayIsGregorianOnAJapaneseCalendarPhone() {
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = Calendar.current.timeZone
        let day = PLClock.testDay
        XCTAssertEqual(japanese.dateComponents([.era, .year, .month, .day], from: day).day, 11)
        XCTAssertEqual(Calendar(identifier: .gregorian).component(.year, from: day), 2026)
    }

    func testUnitTestHostKeepsTheDeviceClock() {
        XCTAssertLessThan(abs(PLClock.now.timeIntervalSinceNow), 2)
    }
}
