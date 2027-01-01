import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PRD 7.7, a band reads band): what a song's page calls the group is the word for the group that holds the song, whichever group is open.
@MainActor
final class SongGroupWordsTests: XCTestCase {
    func testASongsWordsAreThoseOfTheGroupThatHoldsItWhicheverGroupIsOpen() throws {
        let store = Store(directory: nil)
        store.seedTwoGroups()
        let churchSong = "11111111-1111-1111-1111-111111111111"
        let bandSong = "22222222-2222-2222-2222-222222222222"
        XCTAssertEqual(store.groups.count, 2)
        for open in store.groups {
            store.open(group: open.id)
            XCTAssertEqual(store.kind, open.church.kind, "\(open.church.name) did not open")
            XCTAssertEqual(store.words(ofSong: churchSong).kind, .church, "the church's song, with \(open.church.name) open")
            XCTAssertEqual(store.words(ofSong: bandSong).kind, .band, "the band's song, with \(open.church.name) open")
            XCTAssertEqual(store.words(ofSong: "own-wayfaring").kind, open.church.kind, "a song of the person's own takes the open group's words")
        }
    }
}
