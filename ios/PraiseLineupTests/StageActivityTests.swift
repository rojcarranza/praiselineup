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

/// Intent (PLS-529, "the update also watches each song's title"): what the view watches to update the Lock Screen is the state it shows,
/// so a change to anything shown changes it and nothing else does.
extension StageActivityTests {
    func testSwappingTheNextSongInTheSameKeyChangesWhatIsShown() {
        let swapped = [songs[0], (title: "Great Is Thy Faithfulness", key: "D"), songs[2]]
        XCTAssertNotEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: swapped, index: 0))
    }

    func testRenamingTheSongOnScreenChangesWhatIsShown() {
        let renamed = [(title: "Amazing Grace (new tune)", key: "G"), songs[1], songs[2]]
        XCTAssertNotEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: renamed, index: 0))
    }

    func testChangeBeyondTheNextSongChangesNothingShown() {
        let later = [songs[0], songs[1], (title: "Another", key: "E")]
        XCTAssertEqual(StageActivityAttributes.state(songs: songs, index: 0), StageActivityAttributes.state(songs: later, index: 0))
    }
}
