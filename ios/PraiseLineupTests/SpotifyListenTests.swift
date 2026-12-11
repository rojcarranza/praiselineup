import XCTest
@testable import PraiseLineup

/// PLS-64 piece one: Listen opens the song in Spotify from a title search or a pasted link remembered per song on the device.
final class SpotifyListenTests: XCTestCase {
    // Intent: with nothing remembered, Listen searches Spotify for the title.
    func testSearchUsesTheTitle() {
        XCTAssertEqual(SpotifyListen.url(title: "Who You Say I Am", remembered: nil).absoluteString, "https://open.spotify.com/search/Who%20You%20Say%20I%20Am")
        XCTAssertEqual(SpotifyListen.url(title: "Holy / Holy? #1", remembered: nil).absoluteString, "https://open.spotify.com/search/Holy%20%2F%20Holy%3F%20%231")
    }

    // Intent: a remembered link wins over the search.
    func testRememberedLinkWins() {
        let link = URL(string: "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC")!
        XCTAssertEqual(SpotifyListen.url(title: "Anything", remembered: link), link)
    }

    // Intent: a link pasted from Spotify's share sheet (any form it comes in) is accepted and cleaned; anything else is refused.
    func testParsesPastedLinks() {
        let plain = "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"
        XCTAssertEqual(SpotifyListen.parse("  \(plain)?si=abc123 \n")?.absoluteString, plain)
        XCTAssertEqual(SpotifyListen.parse("https://open.spotify.com/intl-de/track/4uLU6hMCjMI75M1A2tKUQC?si=x")?.absoluteString, plain)
        XCTAssertEqual(SpotifyListen.parse("spotify:track:4uLU6hMCjMI75M1A2tKUQC")?.absoluteString, plain)
        XCTAssertEqual(SpotifyListen.parse("https://open.spotify.com/album/1A2tKUQC")?.absoluteString, "https://open.spotify.com/album/1A2tKUQC")
        for bad in ["", "hello", "https://example.com/track/4uLU6hMCjMI75M1A2tKUQC", "http://open.spotify.com/track/abc",
                    "https://open.spotify.com/track", "https://open.spotify.com/user/abc", "spotify:track", "https://open.spotify.com.evil.com/track/abc"] {
            XCTAssertNil(SpotifyListen.parse(bad), bad)
        }
    }

    // Intent: the pick is remembered per song, on this device, and can be forgotten.
    func testRememberedPerSong() {
        let suite = UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!
        let recordings = RememberedRecordings(defaults: suite)
        let a = URL(string: "https://open.spotify.com/track/aaa")!
        recordings.set(a, for: "song-a")
        XCTAssertEqual(RememberedRecordings(defaults: suite).link(for: "song-a"), a)
        XCTAssertNil(recordings.link(for: "song-b"))
        recordings.set(nil, for: "song-a")
        XCTAssertNil(recordings.link(for: "song-a"))
    }

    // Intent: a length read for a saved Spotify pick is kept with that pick only; a pick changed meanwhile is not replaced (review of PLS-706 part 2).
    func testALengthIsKeptOnlyForThePickItWasReadFor() {
        let recordings = RememberedRecordings(defaults: UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!)
        recordings.setTrack(SpotifyTrack(uri: "spotify:track:new", title: "N", artist: "A"), for: "song-a")
        recordings.keepLength(215, ofTrack: "spotify:track:old", for: "song-a")
        XCTAssertEqual(recordings.track(for: "song-a")?.uri, "spotify:track:new")
        XCTAssertNil(recordings.track(for: "song-a")?.duration)
        recordings.keepLength(215, ofTrack: "spotify:track:new", for: "song-a")
        XCTAssertEqual(recordings.track(for: "song-a")?.duration, 215)
        recordings.setTrack(nil, for: "song-a")
        recordings.keepLength(215, ofTrack: "spotify:track:new", for: "song-a")
        XCTAssertNil(recordings.track(for: "song-a"))
    }
}

/// PLS-1065 fix 6: LRCLIB and ReccoBeats get the chart's own title and artist, never a Spotify pick's track data (Spotify's Developer Terms
/// IV.2.5, Policy III.5 and III.9). A song timed from its pick takes only an Apple Music pick.
final class TimingPickTests: XCTestCase {
    @MainActor func testASpotifyPickNeverTimesASongAndAnAppleMusicPickDoes() {
        let picks = RememberedRecordings(defaults: UserDefaults(suiteName: "pl-test-\(UUID().uuidString)")!)
        let spotifyPick = SpotifyTrack(
            uri: "spotify:track:1mMmA3puXjtI9EzrScvE86", title: "Who You Say I Am", artist: "Hillsong Worship", duration: 303)
        picks.setTrack(spotifyPick, for: "song-a")
        XCTAssertNil(TimingPick.current(for: "song-a", picks: picks), "a Spotify pick's title, artist and length would go to LRCLIB")
        picks.setAppleTrack(AppleMusicTrack(id: "1440866375", title: "Who You Say I Am", artist: "Hillsong Worship", duration: 302), for: "song-a")
        let expected = TimingPick(
            recording: .init(title: "Who You Say I Am", artist: "Hillsong Worship", duration: 302), id: "apple:1440866375")
        XCTAssertEqual(TimingPick.current(for: "song-a", picks: picks), expected)
    }
}
