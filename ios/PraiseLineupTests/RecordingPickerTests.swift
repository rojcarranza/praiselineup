// Moved from ios/README.md, where this suite was described (README line 141):
//
// Also described together with `SingAlongTests`: see the comment at the top of `SingAlongTests.swift`.

import XCTest
@testable import PraiseLineup

/// PLS-492 change 30 (Recording picker) and PLS-529's addition: Listen's search, pick, keep and forget, and the choice between the recording and
/// its sing-along version, are one rule for Spotify and Apple Music. Each test names the fault a person met before it.
@MainActor
final class RecordingPickerTests: XCTestCase {
    private typealias Picker = RecordingPicker<SpotifyTrack>
    private let one = SpotifyTrack(uri: "spotify:track:one", title: "Way Maker", artist: "Sinach")
    private let two = SpotifyTrack(uri: "spotify:track:two", title: "Way Maker (Instrumental)", artist: "Backing")
    private func result(_ track: SpotifyTrack) -> SingAlongResult<SpotifyTrack> { SingAlongResult(track: track, key: nil, match: .other) }

    // Intent (the audit's first fault): after a failed search, Keep the saved recording shows the saved view with no search error under Play here.
    func testKeepAfterAFailedSearchLeavesNoError() {
        var picker = Picker(version: .recording, hasSaved: true, canSearch: true)
        picker.handle(.changeTapped)
        picker.handle(.searchFailed(search: picker.search, .unreachable))
        XCTAssertEqual(picker.state, .searchFailed(.unreachable))
        XCTAssertTrue(picker.canKeep)
        picker.handle(.keepTapped)
        XCTAssertEqual(picker.state, .saved)
    }

    // Intent: Nothing found is only ever the answer of a search, never what shows before it; a saved pick opens on itself with no search.
    func testASearchIsLookingUntilItAnswers() {
        var picker = Picker(version: .recording, hasSaved: false, canSearch: true)
        XCTAssertEqual(picker.state, .looking)
        let effects = picker.handle(.opened(version: .recording, hasSaved: false, canSearch: true, changing: false))
        XCTAssertEqual(effects, [.search(id: picker.search, version: .recording)])
        XCTAssertEqual(picker.state, .looking)
        picker.handle(.found(search: picker.search, [], failedSearches: 0))
        XCTAssertEqual(picker.state, .nothingFound)

        var saved = Picker(version: .recording, hasSaved: true, canSearch: false)
        XCTAssertEqual(saved.state, .saved, "a song with a saved pick never opens on the picker")
        XCTAssertEqual(saved.handle(.opened(version: .recording, hasSaved: true, canSearch: true, changing: false)), [])
        XCTAssertEqual(saved.state, .saved)
    }

    // Intent: the strip's Change recording on a version with no Apple Music pick, before Apple Music can search, says it is looking, not
    // "Pick a version" over an empty list.
    func testChangingBeforeTheServiceCanSearchSaysLooking() {
        var picker = Picker(version: .singAlong, hasSaved: false, canSearch: false, changing: true)
        XCTAssertEqual(picker.state, .cannotSearchYet(changing: true))
        XCTAssertTrue(picker.isLooking)
        picker.handle(.accessChanged(canSearch: true))
        XCTAssertEqual(picker.state, .looking)
        XCTAssertTrue(picker.isLooking)
        picker.handle(.found(search: picker.search, [], failedSearches: 0))
        XCTAssertFalse(picker.isLooking)
    }

    // Intent (the audit's fourth fault): the strip's Change recording opens Listen on the results, with Keep to go back.
    func testChangeFromTheStripOpensOnTheResults() {
        var picker = Picker(version: .recording, hasSaved: true, canSearch: true, changing: true)
        XCTAssertEqual(picker.state, .looking)
        XCTAssertTrue(picker.canKeep)
        let effects = picker.handle(.opened(version: .recording, hasSaved: true, canSearch: true, changing: true))
        XCTAssertEqual(effects, [.search(id: picker.search, version: .recording)])
        picker.handle(.found(search: picker.search, [result(one)], failedSearches: 0))
        XCTAssertEqual(picker.state, .results([result(one)]))
    }

    // Intent: an answer to a search the person left (Keep, a pick, a newer search) never replaces what shows now.
    func testALateAnswerChangesNothing() {
        var picker = Picker(version: .recording, hasSaved: true, canSearch: true)
        picker.handle(.changeTapped)
        let old = picker.search
        picker.handle(.keepTapped)
        picker.handle(.found(search: old, [result(one)], failedSearches: 0))
        XCTAssertEqual(picker.state, .saved)
        picker.handle(.changeTapped)
        picker.handle(.changeTapped)
        let newer = picker.search
        picker.handle(.found(search: old, [result(two)], failedSearches: 0))
        XCTAssertEqual(picker.state, .looking)
        picker.handle(.found(search: newer, [result(one)], failedSearches: 0))
        XCTAssertEqual(picker.state, .results([result(one)]))
    }

    // Intent (PLS-529): when one or two of the three searches fail and the rest find nothing, Listen says a search failed, not that no version exists.
    func testFailedSearchesAreNotNoneFound() {
        var picker = Picker(version: .singAlong, hasSaved: false, canSearch: true)
        picker.handle(.found(search: picker.search, [], failedSearches: 2))
        XCTAssertEqual(picker.state, .searchFailed(.someSearchesFailed))
        var found = Picker(version: .singAlong, hasSaved: false, canSearch: true)
        found.handle(.found(search: found.search, [result(two)], failedSearches: 1))
        XCTAssertEqual(found.state, .results([result(two)]), "a list that was found is shown even when a search failed")
    }

    // Intent (the audit's fourth fault of Spotify): a sign-out during a search says so, and the search's own answer is late.
    func testSignOutDuringASearchIsNamed() {
        var picker = Picker(version: .singAlong, hasSaved: false, canSearch: true)
        let number = picker.search
        picker.handle(.signedOut)
        XCTAssertEqual(picker.state, .signedOut)
        picker.handle(.found(search: number, [result(two)], failedSearches: 0))
        XCTAssertEqual(picker.state, .signedOut)
    }

    // Intent (PLS-529): the pick shown always belongs to the shown version: a change of version loads that version's pick or searches for one.
    func testAChangeOfVersionLoadsThatVersionsPick() {
        var picker = Picker(version: .singAlong, hasSaved: true, canSearch: true)
        XCTAssertEqual(picker.handle(.versionChanged(version: .recording, hasSaved: false)), [.search(id: picker.search, version: .recording)])
        XCTAssertEqual(picker.version, .recording)
        XCTAssertFalse(picker.hasSaved)
        XCTAssertEqual(picker.handle(.versionChanged(version: .singAlong, hasSaved: true)), [])
        XCTAssertEqual(picker.state, .saved)
        XCTAssertEqual(picker.version, .singAlong)
    }

    // Intent: a pick is kept and plays at once; Forget from the saved view drops the pick and searches again, and from the picker only drops the pick behind it.
    func testPickAndForget() {
        var picker = Picker(version: .recording, hasSaved: false, canSearch: true)
        picker.handle(.found(search: picker.search, [result(one)], failedSearches: 0))
        XCTAssertEqual(picker.handle(.picked(one)), [.save(one, .recording), .playSaved(.recording)])
        XCTAssertEqual(picker.state, .saved)
        XCTAssertEqual(picker.handle(.playTapped), [.playSaved(.recording)])
        let effects = picker.handle(.forgot)
        XCTAssertEqual(effects, [.forget(.recording), .search(id: picker.search, version: .recording)])
        XCTAssertEqual(picker.state, .looking)
        var changing = Picker(version: .recording, hasSaved: true, canSearch: true, changing: true)
        XCTAssertEqual(changing.handle(.forgot), [.forget(.recording)])
        XCTAssertEqual(changing.state, .looking)
        XCTAssertFalse(changing.canKeep, "with the pick forgotten there is nothing to keep")
    }

    // Intent (the audit's third fault of Apple Music): until Apple Music can search, a song with no pick waits; allowing it starts the search,
    // and a saved pick never turns into a search by the access being read.
    func testAppleMusicSearchesOnceItCan() {
        var picker = Picker(version: .recording, hasSaved: false, canSearch: false)
        XCTAssertEqual(picker.state, .cannotSearchYet(changing: false))
        XCTAssertEqual(picker.handle(.accessChanged(canSearch: true)), [.search(id: picker.search, version: .recording)])
        XCTAssertEqual(picker.state, .looking)
        picker.handle(.accessChanged(canSearch: false))
        XCTAssertEqual(picker.state, .cannotSearchYet(changing: false))
        var saved = Picker(version: .recording, hasSaved: true, canSearch: false)
        XCTAssertEqual(saved.handle(.accessChanged(canSearch: true)), [])
        XCTAssertEqual(saved.state, .saved)
        var changing = Picker(version: .recording, hasSaved: true, canSearch: false, changing: true)
        XCTAssertEqual(changing.handle(.accessChanged(canSearch: true)), [.search(id: changing.search, version: .recording)])
    }

    // MARK: The model runs the effects

    private func model(hasSaved: Bool = false, changing: Bool = false, find: @escaping @MainActor (RecordingMode) async throws -> RecordingPickerFound<SpotifyTrack>)
        -> (RecordingPickerModel<SpotifyTrack>, Box) {
        let model = RecordingPickerModel<SpotifyTrack>(version: .recording, hasSaved: hasSaved, canSearch: true, changing: changing)
        let box = Box()
        model.find = find
        model.perform = { box.effects.append($0) }
        return (model, box)
    }
    private final class Box { var effects: [RecordingPicker<SpotifyTrack>.Effect] = [] }

    private func settle() async { for _ in 0..<5 { await Task.yield() } }

    // Intent: a search answers into the picker, and a pick is handed to the device and the player in that order.
    func testAnAnswerReachesThePickerAndAPickIsKept() async {
        let (model, box) = model { _ in RecordingPickerFound(results: [SingAlongResult(track: self.one, key: nil, match: .other)]) }
        model.send(.opened(version: .recording, hasSaved: false, canSearch: true, changing: false))
        XCTAssertEqual(model.picker.state, .looking)
        await settle()
        XCTAssertEqual(model.picker.state, .results([result(one)]))
        model.send(.picked(one))
        XCTAssertEqual(box.effects, [.save(one, .recording), .playSaved(.recording)])
    }

    // Intent: Spotify's sign-out and a failed search each reach the picker as what they are.
    func testSearchErrorsReachThePicker() async {
        let (signedOut, _) = model { _ in throw RecordingPickerError.signedOut }
        signedOut.send(.opened(version: .recording, hasSaved: false, canSearch: true, changing: false))
        await settle()
        XCTAssertEqual(signedOut.picker.state, .signedOut)
        let (failed, _) = model { _ in throw RecordingPickerError.failed(.service("Spotify did not answer. Try again.")) }
        failed.send(.opened(version: .recording, hasSaved: false, canSearch: true, changing: false))
        await settle()
        XCTAssertEqual(failed.picker.state, .searchFailed(.service("Spotify did not answer. Try again.")))
        struct Down: Error {}
        let (other, _) = model { _ in throw Down() }
        other.send(.opened(version: .recording, hasSaved: false, canSearch: true, changing: false))
        await settle()
        XCTAssertEqual(other.picker.state, .searchFailed(.unreachable))
    }

    // Intent: Keep while a search runs stops the answer from replacing the saved pick.
    func testKeepStopsTheRunningSearch() async {
        let gate = AsyncStream<Void>.makeStream()
        let (model, _) = model(hasSaved: true) { _ in
            for await _ in gate.stream { break }
            return RecordingPickerFound(results: [SingAlongResult(track: self.one, key: nil, match: .other)])
        }
        model.send(.changeTapped)
        XCTAssertEqual(model.picker.state, .looking)
        model.send(.keepTapped)
        gate.continuation.yield()
        await settle()
        XCTAssertEqual(model.picker.state, .saved)
    }

    // MARK: The searches

    // Intent (PLS-529): the sing-along version is three searches that report how many failed; the recording is one.
    func testTheSearchCountsFailedSearches() async throws {
        struct Down: Error {}
        let some = try await RecordingPickerSearch.run(version: .singAlong, title: "Way Maker", chartKey: "G", singerKeys: []) { query -> [SpotifyTrack] in
            if query.hasSuffix("karaoke") { throw Down() }
            return []
        }
        XCTAssertEqual(some.failedSearches, 1)
        XCTAssertTrue(some.results.isEmpty)
        let track = one
        let recording = try await RecordingPickerSearch.run(version: .recording, title: "Way Maker", chartKey: "G", singerKeys: []) { _ in [track] }
        XCTAssertEqual(recording.results.map(\.track), [one])
        XCTAssertEqual(recording.failedSearches, 0)
    }

    // Intent: Forget goes back to the recording when the forgotten version was the one chosen last, and clears a pasted link only for the recording.
    func testForgetResetsTheChoiceAndClearsThePastedLink() {
        let defaults = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let store = RememberedRecordings(defaults: defaults)
        store.setTrack(one, for: "s"); store.setSingAlongTrack(two, for: "s"); store.set(URL(string: "https://open.spotify.com/album/abc")!, for: "s"); store.setMode(.singAlong, for: "s")
        store.forgetSpotify(for: "s", mode: .singAlong)
        XCTAssertNil(store.singAlongTrack(for: "s"))
        XCTAssertEqual(store.mode(for: "s"), .recording)
        XCTAssertNotNil(store.track(for: "s"))
        XCTAssertNotNil(store.link(for: "s"))
        store.forgetSpotify(for: "s", mode: .recording)
        XCTAssertNil(store.track(for: "s"))
        XCTAssertNil(store.link(for: "s"))
    }
}
