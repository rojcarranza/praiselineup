import XCTest

@testable import PraiseLineup

/// Intent (PLS-1116): Add from library drew its 1,182 Songbook songs in a `PLListGroup`, which builds every row, and UI tests passed
/// it because they wait out the freeze. A Debug build now stops a `PLListGroup` above 100 rows and names the list.
final class PLListGroupLimitTests: XCTestCase {
    func testAListOfOneHundredRowsIsAllowed() {
        XCTAssertNil(PLListGroupLimit.message(rows: 100, header: "Songs"))
    }

    func testTheSongbookInAListWithAHeaderStopsAndNamesIt() {
        XCTAssertEqual(
            PLListGroupLimit.message(rows: 1182, header: "Songs"),
            "PLListGroup holds 1182 rows in the list headed \"Songs\"; above 100 rows draw it with PLLazyListGroup.")
    }

    func testAListWithNoHeaderStopsToo() {
        XCTAssertEqual(
            PLListGroupLimit.message(rows: 101, header: nil),
            "PLListGroup holds 101 rows in a list with no header; above 100 rows draw it with PLLazyListGroup.")
    }
}
