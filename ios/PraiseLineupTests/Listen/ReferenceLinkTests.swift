import XCTest

@testable import Domain
@testable import PraiseLineup

/// Intent (the task's goal, PRD 6.1 D): each song in a setlist carries Spotify, Apple Music and YouTube links that open in those apps.
final class ReferenceLinkTests: XCTestCase {
    // Intent: only the three services are accepted, as https, and a tracker is cleaned off.
    func testAcceptsTheThreeServicesOnly() {
        XCTAssertEqual(ReferenceLink.parse("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC?si=x")?.service, .spotify)
        XCTAssertEqual(
            ReferenceLink.parse("https://music.apple.com/us/album/grace/123?i=456&uo=4")?.url.absoluteString, "https://music.apple.com/us/album/grace/123?i=456"
        )
        XCTAssertEqual(
            ReferenceLink.parse(" https://www.youtube.com/watch?v=abc123&t=30s&si=zz ")?.url.absoluteString, "https://www.youtube.com/watch?v=abc123")
        XCTAssertEqual(ReferenceLink.parse("https://youtu.be/abc123?si=q")?.service, .youTube)
        for bad in [
            "", "hello", "http://www.youtube.com/watch?v=abc", "https://www.youtube.com/", "https://youtube.com.evil.com/watch?v=a",
            "https://music.apple.com", "https://example.com/track/1", "https://user@youtu.be/abc",
        ] {
            XCTAssertNil(ReferenceLink.parse(bad), bad)
        }
    }

    // Intent: links survive the server, which keeps one note per lineup song: they ride as its last lines and come back out unchanged.
    func testLinksRoundTripThroughTheServerNote() {
        let links = ["https://open.spotify.com/track/abc", "https://youtu.be/xyz"]
        let sent = ReferenceLink.serverNotes(note: "Start soft.\nBuild on verse 3.", links: links)
        XCTAssertEqual(sent, "Start soft.\nBuild on verse 3.\nhttps://open.spotify.com/track/abc\nhttps://youtu.be/xyz")
        let back = ReferenceLink.split(serverNotes: sent ?? "")
        XCTAssertEqual(back.note, "Start soft.\nBuild on verse 3.")
        XCTAssertEqual(back.links, links)
        XCTAssertNil(ReferenceLink.serverNotes(note: nil, links: nil))
        XCTAssertNil(ReferenceLink.split(serverNotes: "https://youtu.be/xyz").note)
        XCTAssertNil(ReferenceLink.split(serverNotes: "Just a note").links)
    }

    // Intent: entries saved before links existed still load.
    func testOldEntryDecodes() throws {
        let entry = try JSONDecoder().decode(LineupEntry.self, from: Data(#"{"songID":"grace"}"#.utf8))
        XCTAssertNil(entry.links)
    }
}
