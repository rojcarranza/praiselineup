import XCTest

@testable import ChordKit
@testable import PraiseLineup

/// Asking ReccoBeats for a recording's tempo (PLS-767 part 1: "any failure leaves timing as built", a miss asked again at most once a day).
/// The answers are real readings for Praise You Anywhere by Brandon Lake (215.746 s), cut to the fields the app reads, with a live version added.
final class RecordingTempoTests: XCTestCase {
    private let search = Data(
        """
        {"content":[
         {"id":"live-1","trackTitle":"Praise You Anywhere - Live","artists":[{"name":"Brandon Lake"}],"durationMs":301000},
         {"id":"1fa93810-7552-4cb8-ba7d-cc085d3aa2d9","trackTitle":"PRAISE YOU ANYWHERE","artists":[{"name":"Brandon Lake"}],"durationMs":215746},
         {"id":"3daea57d-b593-48ee-9877-a860c3bc9a8e","trackTitle":"PRAISE YOU ANYWHERE","artists":[{"name":"Brandon Lake"}],"durationMs":215746},
         {"id":"other-artist","trackTitle":"Praise You Anywhere","artists":[{"name":"A Choir"}],"durationMs":215000}
        ]}
        """.utf8)
    private let features = Data(
        """
        {"content":[
         {"id":"3daea57d-b593-48ee-9877-a860c3bc9a8e","tempo":108.001},
         {"id":"1fa93810-7552-4cb8-ba7d-cc085d3aa2d9","tempo":107.977}
        ]}
        """.utf8)
    private let recording = RecordingTempo.Recording(title: "Praise You Anywhere", artist: "Brandon Lake", duration: 215.7)

    private func store() -> (RecordingTempo.Store, UserDefaults) {
        let suite = "RecordingTempoTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return (RecordingTempo.Store(defaults: defaults), defaults)
    }

    private func response(_ status: Int = 200) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.reccobeats.com")!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    func testOnlyTheTitleIsSentAndNoKey() throws {
        let search = RecordingTempo.searchRequest(for: .init(title: "Praise & Glory", artist: "Brandon Lake", duration: 250))
        let items = try XCTUnwrap(URLComponents(url: XCTUnwrap(search.url), resolvingAgainstBaseURL: false)).queryItems
        XCTAssertEqual(search.url?.host, "api.reccobeats.com")
        XCTAssertEqual(items?.map(\.name), ["searchText", "size"])
        XCTAssertEqual(items?.first?.value, "Praise & Glory")
        XCTAssertNil(search.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(search.httpBody)
        let features = RecordingTempo.featuresRequest(ids: ["a", "b"])
        XCTAssertEqual(features.url?.absoluteString, "https://api.reccobeats.com/v1/audio-features?ids=a,b")
    }

    func testTheRecordingsOwnTrackIsKeptAndAnotherVersionOrArtistIsNot() throws {
        XCTAssertEqual(
            try RecordingTempo.candidates(from: search, for: recording),
            ["1fa93810-7552-4cb8-ba7d-cc085d3aa2d9", "3daea57d-b593-48ee-9877-a860c3bc9a8e"])
        // A length 4 s away is another version (beyond the 3 s the plan allows); 2.5 s away is the same one.
        XCTAssertEqual(try RecordingTempo.candidates(from: search, for: .init(title: "Praise You Anywhere", artist: "Brandon Lake", duration: 219.8)).count, 0)
        XCTAssertEqual(try RecordingTempo.candidates(from: search, for: .init(title: "Praise You Anywhere", artist: "Brandon Lake", duration: 218.2)).count, 2)
        // A song with no artist is not looked up.
        XCTAssertEqual(try RecordingTempo.candidates(from: search, for: .init(title: "Praise You Anywhere", artist: "", duration: 215.7)), [])
    }

    /// A Spotify pick saved before picks kept a length has none: the live version listed first must not win over the recording's own title.
    func testWithNoLengthTheExactTitleComesBeforeALiveVersionListedFirst() throws {
        let ids = try RecordingTempo.candidates(from: search, for: .init(title: "Praise You Anywhere", artist: "Brandon Lake", duration: nil))
        XCTAssertEqual(ids, ["1fa93810-7552-4cb8-ba7d-cc085d3aa2d9", "3daea57d-b593-48ee-9877-a860c3bc9a8e", "live-1"])
    }

    func testTheTempoIsTheFirstTracksAndTheFitRoundsItToWholeBeats() throws {
        let ids = ["1fa93810-7552-4cb8-ba7d-cc085d3aa2d9", "3daea57d-b593-48ee-9877-a860c3bc9a8e"]
        XCTAssertEqual(try RecordingTempo.tempo(from: features, preferring: ids), 107.977)
        XCTAssertEqual(RecordingPace.fitBPM(107.977), 108)
        XCTAssertNil(try RecordingTempo.tempo(from: Data("{\"content\":[{\"id\":\"x\",\"tempo\":0}]}".utf8), preferring: ["x"]))
        XCTAssertThrowsError(try RecordingTempo.tempo(from: Data("not json".utf8), preferring: ids))
    }

    private func lookup(_ store: RecordingTempo.Store, now: Date = Date(), status: Int = 200, calls: inout Int, features: Data? = nil) async throws -> Double? {
        var count = 0
        let answer = features ?? self.features
        defer { calls += count }
        return try await RecordingTempo.lookup(for: recording, store: store, now: now) { request in
            count += 1
            return (request.url?.path.hasSuffix("search") == true ? self.search : answer, self.response(status))
        }
    }

    func testALookupGivesTheTempoAndKeepsItSoTheNextOneAsksNothing() async throws {
        let (store, _) = store()
        var calls = 0
        let first = try await lookup(store, calls: &calls)
        XCTAssertEqual(first, 107.977)
        XCTAssertEqual(calls, 2)
        let again = try await lookup(store, calls: &calls)
        XCTAssertEqual(again, 107.977)
        XCTAssertEqual(calls, 2)
    }

    /// A miss is an answer (nil, kept for a day); a failure is not (it throws, below).
    func testAMissIsAskedAgainOnlyAfterADay() async throws {
        let (store, _) = store()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var calls = 0
        let none = Data("{\"content\":[]}".utf8)
        let first = try await lookup(store, now: start, calls: &calls, features: none)
        XCTAssertNil(first)
        XCTAssertEqual(calls, 2)
        _ = try await lookup(store, now: start.addingTimeInterval(23 * 3600), calls: &calls, features: none)
        XCTAssertEqual(calls, 2)
        let later = try await lookup(store, now: start.addingTimeInterval(25 * 3600), calls: &calls)
        XCTAssertEqual(later, 107.977)
        XCTAssertEqual(calls, 4)
    }

    private func failure(_ body: () async throws -> Double?) async -> Bool {
        do {
            _ = try await body()
            return false
        } catch { return true }
    }

    /// PLS-767 part 1, "a failure must change nothing": every kind of failure throws, so the timer can tell it from a miss, and keeps nothing.
    func testAFailedCallThrowsAndKeepsNothing() async {
        let (store, _) = store()
        var calls = 0
        let refusedFails = await failure { try await lookup(store, status: 503, calls: &calls) }
        XCTAssertTrue(refusedFails, "an error answer")
        let offlineFails = await failure { try await RecordingTempo.lookup(for: recording, store: store) { _ in throw URLError(.notConnectedToInternet) } }
        XCTAssertTrue(offlineFails, "no connection")
        // The second answer fails: the first's search must not be kept as a miss.
        let halfFails = await failure {
            try await RecordingTempo.lookup(for: recording, store: store) { request in
                if request.url?.path.hasSuffix("search") == true { return (self.search, self.response()) }
                throw URLError(.timedOut)
            }
        }
        XCTAssertTrue(halfFails)
        XCTAssertNil(store.entry(for: recording))
        let unreadableFeatures = await failure { try await lookup(store, calls: &calls, features: Data("<html>".utf8)) }
        XCTAssertTrue(unreadableFeatures)
        XCTAssertNil(store.entry(for: recording), "an unreadable features answer is not a miss")
        let unreadableSearch = await failure { try await RecordingTempo.lookup(for: recording, store: store) { _ in (Data("<html>".utf8), self.response()) } }
        XCTAssertTrue(unreadableSearch)
        XCTAssertNil(store.entry(for: recording), "an unreadable search answer is not a miss")
    }

    func testASongWithNoArtistSendsNothingKeepsNothingAndIsNotAFailure() async throws {
        let (store, _) = store()
        let noArtist = RecordingTempo.Recording(title: "Praise You Anywhere", artist: "", duration: 215.7)
        var sent = 0
        let result = try await RecordingTempo.lookup(for: noArtist, store: store) { _ in
            sent += 1
            return (self.search, self.response())
        }
        XCTAssertNil(result)
        XCTAssertEqual(sent, 0)
        XCTAssertNil(store.entry(for: noArtist))
    }

    func testTheKeptTempoSurvivesANewStoreOnTheSamePhone() async throws {
        let (store, defaults) = store()
        var calls = 0
        _ = try await lookup(store, calls: &calls)
        XCTAssertEqual(RecordingTempo.Store(defaults: defaults).entry(for: recording)?.tempo, 107.977)
    }

    /// Reaches the real api.reccobeats.com with a public song title; runs only with `TEST_RUNNER_PL_LIVE_RECCOBEATS=1`, as the other live suites do.
    func testTheLiveServiceGivesPraiseYouAnywhereItsTempoAndTheSecondLookupAsksNothing() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PL_LIVE_RECCOBEATS"] == "1", "set TEST_RUNNER_PL_LIVE_RECCOBEATS=1")
        let (store, _) = store()
        var urls: [String] = []
        var headers: [[String: String]] = []
        let live: (URLRequest) async throws -> (Data, URLResponse) = { request in
            urls.append(request.url?.absoluteString ?? "")
            headers.append(request.allHTTPHeaderFields ?? [:])
            return try await URLSession.shared.data(for: request)
        }
        let first = try await RecordingTempo.lookup(for: recording, store: store, send: live)
        print("LIVE-RECCOBEATS requests:", urls)
        print("LIVE-RECCOBEATS tempo:", String(describing: first), "fit:", first.map(RecordingPace.fitBPM) as Any)
        let tempo = try XCTUnwrap(first, "the live service gave no tempo")
        XCTAssertEqual(tempo, 108, accuracy: 0.1)
        XCTAssertEqual(RecordingPace.fitBPM(tempo), 108)
        XCTAssertEqual(urls.count, 2)
        XCTAssertTrue(urls[0].hasPrefix("https://api.reccobeats.com/v1/track/search?searchText=Praise%20You%20Anywhere&size=25"), urls[0])
        XCTAssertTrue(urls[1].hasPrefix("https://api.reccobeats.com/v1/audio-features?ids="), urls[1])
        XCTAssertFalse(urls.joined().lowercased().contains("lake"), "the artist is not sent")
        XCTAssertTrue(headers.allSatisfy { $0["Authorization"] == nil && $0["Cookie"] == nil })
        let again = try await RecordingTempo.lookup(for: recording, store: store, send: live)
        XCTAssertEqual(again, tempo)
        XCTAssertEqual(urls.count, 2, "the kept tempo is used")
        XCTAssertEqual(store.entry(for: recording)?.tempo, tempo)
    }
}
