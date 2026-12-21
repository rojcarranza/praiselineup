import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Asking LRCLIB for a recording's timed lyrics (PLS-706 part 2). The answer is the start of a real search answer for "Holy, Holy, Holy",
/// each song's lyrics cut to three lines.
final class LRCLibTests: XCTestCase {
    private let answer = Data(
        """
        [
         {"trackName": "Holy, Holy, Holy", "artistName": "Kurt Carr", "duration": 385.0,
          "syncedLyrics": "[00:17.93] Holy, holy, holy, Lord God Almighty\\n[00:33.38] Early in the morning our song shall rise to Thee\\n[00:48.71] Holy, holy, holy, merciful and mighty"},
         {"trackName": "Holy, Holy, Holy", "artistName": "J. Daniel Smith", "duration": 271.0,
          "syncedLyrics": "[00:00.05]Holy, holy, holy, Lord God Almighty\\n[00:13.71]Early in the morning, my song shall rise to Thee\\n[00:26.87]Holy, holy, holy, merciful and mighty"},
         {"trackName": "Holy Holy Holy", "artistName": "Keith Green", "duration": 221.0,
          "syncedLyrics": "[00:13.86] Holy, holy, holy!\\n[00:20.76] Lord God Almighty!\\n[00:27.98] Early in the morning"},
         {"trackName": "Holy Holy Holy", "artistName": "Paul Wilbur", "duration": 342.0, "syncedLyrics": null},
         {"trackName": "Amazing Grace", "artistName": "Someone", "duration": 200.0, "syncedLyrics": "[00:01.00] Amazing grace how sweet the sound"}
        ]
        """.utf8)

    private func firstStart(_ recording: LRCLib.Recording) -> TimeInterval? {
        LRCLib.lyrics(from: answer, for: recording)?.lines.first?.start
    }

    func testTheSameTitleAndPerformerWinsOverTheOthers() {
        XCTAssertEqual(firstStart(.init(title: "Holy, Holy, Holy", artist: "J. Daniel Smith", duration: nil)), 0.05)
        XCTAssertEqual(firstStart(.init(title: "Holy Holy Holy", artist: "Keith Green", duration: nil)), 13.86)
        // Spotify joins a recording's performers with a comma: the first one is the one looked for.
        XCTAssertEqual(firstStart(.init(title: "Holy Holy Holy", artist: "Keith Green, Someone Else", duration: nil)), 13.86)
    }

    func testWithNoPerformerMatchTheClosestLengthWins() {
        XCTAssertEqual(firstStart(.init(title: "Holy, Holy, Holy", artist: "A choir", duration: 270)), 0.05)
        XCTAssertEqual(firstStart(.init(title: "Holy, Holy, Holy", artist: "A choir", duration: 384)), 17.93)
    }

    func testASongWithOtherWordsInItsTitleOrNoTimedLyricsIsNotTheRecording() {
        XCTAssertNil(firstStart(.init(title: "Great Is Thy Faithfulness", artist: "Keith Green", duration: nil)))
        XCTAssertNil(
            LRCLib.lyrics(
                from: Data("[{\"trackName\": \"Holy\", \"artistName\": \"X\", \"syncedLyrics\": null}]".utf8),
                for: .init(title: "Holy", artist: "X", duration: nil)))
        XCTAssertNil(LRCLib.lyrics(from: Data("not json".utf8), for: .init(title: "Holy", artist: "", duration: nil)))
    }

    func testTheSearchSendsOnlyTitleAndArtistAndSaysWhichAppAsks() throws {
        let request = LRCLib.request(for: .init(title: "Praise & Glory", artist: "Brandon Lake", duration: 250))
        let items = try XCTUnwrap(URLComponents(url: XCTUnwrap(request.url), resolvingAgainstBaseURL: false)).queryItems
        XCTAssertEqual(request.url?.host, "lrclib.net")
        XCTAssertEqual(items?.map(\.name), ["track_name", "artist_name"])
        XCTAssertEqual(items?.map(\.value), ["Praise & Glory", "Brandon Lake"])
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "PraiseLineup (iOS)")
        XCTAssertNil(request.httpBody)
    }

    private func lookup(_ recording: LRCLib.Recording, status: Int = 200, body: Data? = nil) async throws -> TimedLyrics {
        let data = body ?? answer
        return try await LRCLib.lyrics(for: recording) { _ in
            (data, HTTPURLResponse(url: URL(string: "https://lrclib.net")!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    func testLookupEndsInLyricsOrInTheReasonThereAreNone() async throws {
        let recording = LRCLib.Recording(title: "Holy, Holy, Holy", artist: "J. Daniel Smith", duration: nil)
        let found = try await lookup(recording)
        XCTAssertEqual(found.lines.first?.start, 0.05)
        do {
            _ = try await lookup(.init(title: "Nothing Like It", artist: "", duration: nil))
            XCTFail("no lyrics")
        } catch { XCTAssertEqual(error as? LRCLib.Failure, .noTimedLyrics) }
        do {
            _ = try await lookup(recording, status: 503, body: Data())
            XCTFail("refused")
        } catch { XCTAssertEqual(error as? LRCLib.Failure, .unreachable) }
        do {
            _ = try await LRCLib.lyrics(for: recording) { _ in throw URLError(.notConnectedToInternet) }
            XCTFail("offline")
        } catch { XCTAssertEqual(error as? LRCLib.Failure, .unreachable) }
    }
}
