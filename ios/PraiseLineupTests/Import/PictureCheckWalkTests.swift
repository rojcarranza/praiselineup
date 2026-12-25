import CoreGraphics
import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-400's picture check walk): the check page counts the songs it began with, an editor-saved song is not called
/// "already in your library", and Skip to review keeps the songs not yet checked in the import.
final class PictureCheckWalkTests: XCTestCase {
    private func song(_ n: Int) -> Song {
        Song(id: "scan-\(n)", title: "Scan \(n)", artist: "", key: "G", time: "4/4", bpm: 80, chordPro: "{title: Scan \(n)}\n[G]Words")
    }

    private func picture() -> PictureCheck { PictureCheck(pages: [], unsureChords: []) }

    private func review(_ count: Int) -> ImportReview {
        ImportReview(songs: (1...count).map { ImportSong(song: song($0), files: ["scan\($0).jpg"], picture: picture()) }, fileCount: count)
    }

    /// The editor saving the last song used to shorten the list the page read, so the page showed an earlier song titled "3 of 2".
    func testTheEditorSavingTheLastSongEndsTheWalkAfterTheLastPage() {
        var walk = PictureCheckWalk(songIDs: ["scan-1", "scan-2", "scan-3"])
        walk.looksRight()
        walk.looksRight()
        XCTAssertEqual(walk.currentID, "scan-3")
        XCTAssertEqual(walk.position, 3)
        walk.edit()
        XCTAssertEqual(walk.phase, .editing)
        walk.editorSaved()
        XCTAssertEqual(walk.phase, .reviewing, "no earlier song comes back after the last one is saved")
        XCTAssertNil(walk.currentID)
        XCTAssertEqual(walk.marks, [.looksRight, .looksRight, .savedByEditor])
        XCTAssertEqual(walk.total, 3, "the count stays what the walk began with")
    }

    func testTheEditorSavingAMiddleSongMovesOnToTheNextOne() {
        var walk = PictureCheckWalk(songIDs: ["a", "b", "c"])
        walk.edit()
        walk.editorSaved()
        XCTAssertEqual(walk.currentID, "b")
        XCTAssertEqual(walk.position, 2)
        XCTAssertEqual(walk.total, 3)
        XCTAssertEqual(walk.phase, .checking)
    }

    func testClosingTheEditorWithoutSavingKeepsTheSongOnThePage() {
        var walk = PictureCheckWalk(songIDs: ["a", "b"])
        walk.edit()
        walk.editorCancelled()
        XCTAssertEqual(walk.currentID, "a")
        XCTAssertEqual(walk.phase, .checking)
        XCTAssertEqual(walk.marks, [.unchecked, .unchecked])
    }

    func testSkipToReviewLeavesTheRestUncheckedAndEndsTheWalk() {
        var walk = PictureCheckWalk(songIDs: ["a", "b", "c", "d"])
        walk.looksRight()
        walk.skipToReview()
        XCTAssertEqual(walk.phase, .reviewing)
        XCTAssertEqual(walk.marks, [.looksRight, .unchecked, .unchecked, .unchecked])
        XCTAssertEqual(walk.uncheckedCount, 3)
        walk.looksRight()
        XCTAssertEqual(walk.marks, [.looksRight, .unchecked, .unchecked, .unchecked], "a finished walk takes no more events")
    }

    func testSkipOffersNothingOnTheLastSongAndAnEmptyWalkIsAlreadyOver() {
        var walk = PictureCheckWalk(songIDs: ["a", "b"])
        XCTAssertTrue(walk.hasMore)
        walk.looksRight()
        XCTAssertFalse(walk.hasMore)
        XCTAssertEqual(PictureCheckWalk(songIDs: []).phase, .reviewing)
    }

    func testAnEventOutOfItsPhaseChangesNothing() {
        var walk = PictureCheckWalk(songIDs: ["a", "b"])
        walk.editorSaved()
        XCTAssertEqual(walk.index, 0)
        walk.edit()
        walk.looksRight()
        walk.skipToReview()
        XCTAssertEqual(walk.phase, .editing, "the page under the editor does not move")
        XCTAssertEqual(walk.index, 0)
    }

    /// Skipping must not drop songs: the unchecked ones are still what Save saves.
    func testSkippedSongsStayInTheReviewToBeSaved() {
        let r = review(3)
        XCTAssertEqual(r.newSongs.map(\.id), ["scan-1", "scan-2", "scan-3"])
        XCTAssertEqual(r.pictureSongs.count, 3)
    }

    /// A song the editor saved is in the library, but it is not "already in your library": the review says what the person did.
    func testASongTheEditorSavedIsNotCalledAlreadyInTheLibrary() {
        var r = review(2)
        r.songs[0].savedByEditor = true
        r.songs[0].picture = nil
        XCTAssertEqual(r.alreadyCount, 0)
        XCTAssertEqual(r.savedByEditorCount, 1)
        XCTAssertEqual(r.newSongs.map(\.id), ["scan-2"], "the editor's song is not saved a second time")
        XCTAssertEqual(r.summary, "2 files read. 1 song to save, 1 saved in the editor.")
        r.songs[1].savedByEditor = true
        XCTAssertEqual(r.summary, "2 files read. Every song is saved.")
    }

    func testTheSummaryStillNamesSongsAlreadyInTheLibrary() {
        var r = review(2)
        r.songs[0].alreadyInLibrary = true
        XCTAssertEqual(r.summary, "2 files read. 1 song to save, 1 already in your library.")
        r.songs[1].savedByEditor = true
        XCTAssertEqual(r.summary, "2 files read. Every song is saved or already in your library.")
        r.songs[1].savedByEditor = false
        r.songs[1].alreadyInLibrary = true
        XCTAssertEqual(r.summary, "2 files read. Every song is already in your library.")
    }
}
