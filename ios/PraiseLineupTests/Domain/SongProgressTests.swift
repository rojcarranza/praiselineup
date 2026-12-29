import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (PLS-975, from the owner's approved plan PLS-751): a private progress mark per song (Learning, Can play, By heart) that follows the
/// person with their other song settings; marking a song ready, or the tempo ladder reaching the song's tempo, offers Can play; the app never
/// lowers a mark by itself.
@MainActor
final class SongProgressTests: XCTestCase {
    private func store() -> (Store, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-progress-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return (Store(directory: dir), dir)
    }

    func testAMarkIsKeptPerSong() {
        let (store, dir) = store()
        store.setProgress(.byHeart, for: "holy")
        let again = Store(directory: dir)
        XCTAssertEqual(again.prefs("holy").progress, .byHeart)
        XCTAssertNil(again.prefs("grace").progress, "another song is unaffected")
    }

    func testMarkingReadyOffersCanPlayOnlyBelowIt() {
        let (store, _) = store()
        store.setReady(true, for: "holy")
        XCTAssertEqual(store.prefs("holy").shownOffer, .ready)
        store.setProgress(.canPlay, for: "holy")
        XCTAssertNil(store.prefs("holy").shownOffer, "taking the offer ends it")

        store.setProgress(.byHeart, for: "fount")
        store.setReady(true, for: "fount")
        XCTAssertNil(store.prefs("fount").shownOffer, "a song known by heart is offered nothing lower")
        XCTAssertEqual(store.prefs("fount").progress, .byHeart, "marking ready never lowers a mark")
    }

    func testClosingTheOfferLeavesTheMark() {
        let (store, _) = store()
        store.setProgress(.learning, for: "holy")
        store.setReady(true, for: "holy")
        store.dismissCanPlayOffer(for: "holy")
        XCTAssertNil(store.prefs("holy").shownOffer)
        XCTAssertEqual(store.prefs("holy").progress, .learning)
    }

    func testTheLadderReachingTheSongsTempoOffersCanPlay() {
        var p = SongPrefs()
        p.practiceBpm = 70
        p.ladderReached(72, target: 72)
        XCTAssertNil(p.practiceBpm, "the song's own tempo is kept as none, so it follows the team")
        XCTAssertEqual(p.shownOffer, .tempo(72))

        var below = SongPrefs()
        below.practiceBpm = 60
        below.ladderReached(66, target: 72)
        XCTAssertEqual(below.practiceBpm, 66)
        XCTAssertNil(below.shownOffer, "a step below the song's tempo offers nothing")

        var already = SongPrefs()
        already.ladderReached(72, target: 72)
        XCTAssertNil(already.shownOffer, "a pass at the song's tempo it already played at offers nothing")
    }

    func testTheMarkTravelsWithTheOtherSongSettings() {
        var state = SavedState()
        let id = UUID()
        var p = SongPrefs()
        XCTAssertNil(state.prefBody(p).progress, "a mark not picked here is left out, which keeps the server's (PRD 6.6 rule 5)")
        p.progress = .canPlay
        p.noteChanges(since: SongPrefs())
        XCTAssertEqual(state.prefBody(p).progress, "can-play")
        let marked = p
        p.progress = nil
        p.noteChanges(since: marked)
        XCTAssertEqual(state.prefBody(p).progress, "", "a mark the person clears is sent as a clear")

        func dto(_ progress: String?) -> PrefDTO {
            PrefDTO(
                songID: id, viewKey: nil, capo: 0, lyricsOnly: false, textSize: nil, fitOn: true, columns: "auto", showNotes: true,
                practiceTempo: nil, chordMarks: nil, addedChords: nil, showDiagrams: nil, progress: progress)
        }
        state.applyPref(dto("by-heart"))
        XCTAssertEqual(state.prefs[id.uuidString]?.progress, .byHeart)
        state.applyPref(dto(nil))
        XCTAssertEqual(state.prefs[id.uuidString]?.progress, .byHeart, "a server that does not keep marks leaves the device's")
        state.applyPref(dto(""))
        XCTAssertNil(state.prefs[id.uuidString]?.progress, "a mark cleared on another device clears here")
    }
}
