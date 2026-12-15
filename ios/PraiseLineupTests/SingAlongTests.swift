// Moved from ios/README.md, where this suite was described (README line 141):
//
// `SingAlongTests` covers the two picks per service, the version chosen last and what stage mode plays, reading a key
// from real titles, the merged list (the song's title only, the chart's key first, at most 10) and one failed search
// left out, with the count of failed searches told; `RecordingPickerTests` covers the one recording picker both
// services share (`RecordingPicker.handle` and `RecordingPickerModel`): Looking until a search answers, a late answer
// changing nothing, failed searches not read as nothing found, a Spotify sign-out during a search named, Keep
// stopping the search and leaving no error, the strip's Change recording opening on the results, a change of version
// loading that version's pick, pick and forget, and Apple Music searching once it can; `AppleMusicStripUITests` picks
// a sing-along version once and switches between the two versions in the strip, and `ListenStripUITests` checks that
// Sing along opens Listen on the Sing-along choice when the song has no pick.

import XCTest
@testable import PraiseLineup

/// PLS-490: Listen plays a sing-along version of a song from the person's own Spotify or Apple Music, picked once per song.
/// The titles below are real ones from Apple's public iTunes Search on the Dutch store (instrumental, backing and karaoke searches).
final class SingAlongTests: XCTestCase {
    private func store() -> RememberedRecordings { RememberedRecordings(defaults: UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!) }

    // Intent: the store keeps the recording and the sing-along pick apart, per service and per song, and remembers which one played last.
    func testStoreKeepsThePicksApartPerService() {
        let defaults = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let recordings = RememberedRecordings(defaults: defaults)
        let recording = SpotifyTrack(uri: "spotify:track:rec", title: "Way Maker", artist: "Sinach")
        let singAlong = SpotifyTrack(uri: "spotify:track:sing", title: "Way Maker (Instrumental)", artist: "Will Morrison")
        let appleRecording = AppleMusicTrack(id: "1", title: "Way Maker", artist: "Sinach", duration: 300)
        let appleSingAlong = AppleMusicTrack(id: "2", title: "Way Maker (Medium Key - G) [Performance Backing Track]", artist: "Primotrax Worship", duration: 290)
        recordings.setTrack(recording, for: "way")
        recordings.setSingAlongTrack(singAlong, for: "way")
        recordings.setAppleTrack(appleRecording, for: "way")
        recordings.setAppleSingAlongTrack(appleSingAlong, for: "way")

        let again = RememberedRecordings(defaults: defaults)
        XCTAssertEqual(again.track(for: "way", mode: .recording), recording)
        XCTAssertEqual(again.track(for: "way", mode: .singAlong), singAlong)
        XCTAssertEqual(again.appleTrack(for: "way", mode: .recording), appleRecording)
        XCTAssertEqual(again.appleTrack(for: "way", mode: .singAlong), appleSingAlong)
        XCTAssertEqual(again.playableURI(for: "way", mode: .singAlong), "spotify:track:sing")
        // The two services keep their own keys on the device.
        XCTAssertNotNil(defaults.data(forKey: "spotifySingAlong.way"))
        XCTAssertNotNil(defaults.data(forKey: "appleMusicSingAlong.way"))
        // Another song has no pick, and forgetting one pick leaves the rest.
        XCTAssertNil(again.singAlongTrack(for: "other"))
        again.setSingAlongTrack(nil, for: "way")
        XCTAssertNil(again.singAlongTrack(for: "way"))
        XCTAssertEqual(again.appleSingAlongTrack(for: "way"), appleSingAlong)
        XCTAssertEqual(again.track(for: "way"), recording)
    }

    // Intent: the version the person chose last is remembered and starts as the recording. A fresh store forgets it with every other
    // Listen key (ListenFixesTests.testAFreshStoreForgetsEveryListenKey).
    func testLastChosenVersionIsRemembered() {
        let recordings = store()
        XCTAssertEqual(recordings.mode(for: "way"), .recording)
        recordings.setMode(.singAlong, for: "way")
        XCTAssertEqual(recordings.mode(for: "way"), .singAlong)
        XCTAssertEqual(recordings.mode(for: "other"), .recording)
        recordings.setMode(.recording, for: "way")
        XCTAssertEqual(recordings.mode(for: "way"), .recording)
    }

    // Intent: stage mode's one play control plays the version chosen last, and the recording when the sing-along pick is gone.
    @MainActor func testStagePlaysTheVersionChosenLast() {
        let recordings = store()
        let rec = AppleMusicTrack(id: "1", title: "Way Maker", artist: "Sinach", duration: 300)
        let sing = AppleMusicTrack(id: "2", title: "Way Maker (Instrumental)", artist: "Will Morrison", duration: 280)
        recordings.setAppleTrack(rec, for: "way"); recordings.setAppleSingAlongTrack(sing, for: "way")
        func source() -> RecordingSession.Source? { RecordingSession.source(for: "way", spotifyConnected: false, appleReady: true, remembered: recordings) }
        XCTAssertEqual(source(), .appleMusic(rec))
        recordings.setMode(.singAlong, for: "way")
        XCTAssertEqual(source(), .appleMusic(sing))
        // The switch asks for exactly one version, with no fallback.
        XCTAssertEqual(RecordingSession.pick(for: "way", mode: .recording, spotifyConnected: false, appleReady: true, remembered: recordings), .appleMusic(rec))
        recordings.setAppleSingAlongTrack(nil, for: "way")
        XCTAssertNil(RecordingSession.pick(for: "way", mode: .singAlong, spotifyConnected: false, appleReady: true, remembered: recordings))
        XCTAssertEqual(source(), .appleMusic(rec))
        XCTAssertNil(RecordingSession.source(for: "way", spotifyConnected: false, appleReady: false, remembered: recordings))
    }

    // Intent: a key named in a version's title is read as a tag (real titles).
    func testReadsKeysFromRealTitles() {
        let cases: [(String, String?, [String])] = [
            ("Amazing Grace (My Chains Are Gone) (High Key - Bb - Performance Backing Track)", "High key · B♭", ["B♭"]),
            ("Amazing Grace (My Chains Are Gone) (Medium Key - G - with Backing Vocals - Performance Backing Track)", "Medium key · G", ["G"]),
            ("Amazing Grace (My Chains Are Gone) (Performance Track In Key of G With Background Vocals)", "G", ["G"]),
            ("Amazing Grace (My Chains Are Gone) [Low Key Performance Track Without Background Vocals]", "Low key", []),
            ("Cornerstone: My Hope Is Built On Nothing Less (High Key: Eb) [Performance Backing Track]", "High key · E♭", ["E♭"]),
            ("In Christ Alone (Low Key: C# - Performance Backing track)", "Low key · D♭", ["D♭"]),
            ("Mighty To Save (Low Key - F# - Performance Backing Track)GBCEU1349003", "Low key · F♯", ["F♯"]),
            ("Gratitude (Performance Track In Key of C-D With Background Vocals)", "C-D", ["C", "D"]),
            ("Gratitude (Performance Track In Key of Eb-F)", "E♭-F", ["E♭", "F"]),
            ("The Battle Belongs To the Lord (High Key - Em - without Backing Vocals - Performance Backing Track)", "High key · Em", ["Em"]),
            ("This Is Amazing Grace (Instrumental High Key)", "High key", []),
            ("Goodness of God(Medium Key - Ab - without Backing Vocals) [Performance Backing Track]", "Medium key · A♭", ["A♭"]),
            ("Raise a Hallelujah (Medium Key - C - Lead Vocal - Female) [Performance Backing Track]", "Medium key · C", ["C"]),
            ("Goodness of God (Instrumental)", nil, []),
            ("Goodness of God (Live)", nil, []),
            ("Keys of the Kingdom (Karaoke Version)", nil, []),
        ]
        for (title, label, keys) in cases {
            let read = SingAlongKey.read(title)
            XCTAssertEqual(read?.label, label, title)
            XCTAssertEqual(read?.keys ?? [], keys, title)
        }
    }

    private func track(_ id: String, _ title: String) -> SpotifyTrack { SpotifyTrack(uri: "spotify:track:\(id)", title: title, artist: "Someone") }

    // Intent: the three searches merge into one list of titles that hold the song's title, in the chart's key first, at most 10.
    func testMergeKeepsTheSongSortsYourKeyFirstAndCaps() {
        let instrumental = [track("a", "Goodness of God (Instrumental)"), track("b", "Goodness of God (Live)"), track("z", "Way Maker (Instrumental)")]
        let backing = [track("c", "Goodness of God (High Key - B - with Backing Vocals) [Performance Backing Track]"),
                       track("d", "Goodness of God (Medium Key - Ab - without Backing Vocals) [Performance Backing Track]"),
                       track("a", "Goodness of God (Instrumental)")]
        let karaoke = [track("e", "Goodness of God (Low Key - F - with Backing Vocals) [Performance Backing Track]"), track("f", "Goodness Of God - Karaoke Version")]
        let merged = SingAlong.merge([instrumental, backing, karaoke], songTitle: "Goodness of God", chartKey: "A♭", singerKeys: ["F"])
        XCTAssertEqual(merged.map(\.id), ["spotify:track:d", "spotify:track:e", "spotify:track:a", "spotify:track:c", "spotify:track:f", "spotify:track:b"])
        XCTAssertEqual(merged.map(\.match), [.chartKey, .singerKey, .other, .other, .other, .other])
        XCTAssertEqual(merged.first?.key?.label, "Medium key · A♭")

        let many = (0..<30).map { track("t\($0)", "Goodness of God (Instrumental \($0))") }
        XCTAssertEqual(SingAlong.merge([many], songTitle: "Goodness of God", chartKey: "G").count, 10)
        XCTAssertTrue(SingAlong.merge([[track("a", "Anything Else")]], songTitle: "Goodness of God", chartKey: "G").isEmpty)
    }

    // Intent: the search is three title searches: instrumental, backing track and karaoke.
    func testThreeSearchesAndOneFailureIsLeftOut() async throws {
        XCTAssertEqual(SingAlong.queries(title: " Way Maker "), ["Way Maker instrumental", "Way Maker backing track", "Way Maker karaoke"])
        struct Down: Error {}
        let some = try await SingAlong.gather(SingAlong.queries(title: "Way Maker")) { query in
            if query.hasSuffix("karaoke") { throw Down() }
            return [query]
        }
        XCTAssertEqual(some, [["Way Maker instrumental"], ["Way Maker backing track"]])
        do {
            _ = try await SingAlong.gather(SingAlong.queries(title: "x")) { _ -> [String] in throw Down() }
            XCTFail("all three failed and nothing was thrown")
        } catch { XCTAssertTrue(error is Down) }
        // PLS-529: how many failed is told, so a failed search is not read as "none found".
        let counted = try await SingAlong.gatherCounting(SingAlong.queries(title: "x")) { query -> [String] in
            if query.hasSuffix("karaoke") { throw Down() }
            return []
        }
        XCTAssertEqual(counted.failed, 1)
        XCTAssertEqual(counted.lists.count, 2)
    }
}
