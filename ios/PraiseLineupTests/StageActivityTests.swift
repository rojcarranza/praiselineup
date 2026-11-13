import XCTest
@testable import PraiseLineup

/// Intent (PRD 6.3, "Now and next on the Lock Screen"): the Live Activity shows the current and next song of a running setlist.
final class StageActivityTests: XCTestCase {
    private let songs = [(title: "Amazing Grace", key: "G"), (title: "It Is Well", key: "D"), (title: "Come Thou Fount", key: "A")]

    func testMiddleSongShowsNext() {
        let state = StageActivityAttributes.state(songs: songs, index: 1)
        XCTAssertEqual(state?.title, "It Is Well")
        XCTAssertEqual(state?.key, "D")
        XCTAssertEqual(state?.nextTitle, "Come Thou Fount")
        XCTAssertEqual(state?.nextKey, "A")
        XCTAssertEqual(state?.number, 2)
        XCTAssertEqual(state?.count, 3)
    }

    func testLastSongHasNoNext() {
        let state = StageActivityAttributes.state(songs: songs, index: 2)
        XCTAssertNil(state?.nextTitle)
        XCTAssertNil(state?.nextKey)
    }

    func testEmptyOrOutOfRangeShowsNothing() {
        XCTAssertNil(StageActivityAttributes.state(songs: [], index: 0))
        XCTAssertNil(StageActivityAttributes.state(songs: songs, index: 3))
    }
}
