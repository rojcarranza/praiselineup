import Foundation

@testable import PraiseLineup

/// The services a phone asks: every request waits here until a case answers the oldest one, in the shape its service answers.
@MainActor
final class Web {
    private var waiting: [(URLRequest, CheckedContinuation<Data, Never>)] = []
    /// Every request so far, so a phone that is still working on an answer can be told from one that is done.
    private(set) var asked = 0

    func data(for request: URLRequest) async -> Data {
        await withCheckedContinuation {
            asked += 1
            waiting.append((request, $0))
        }
    }

    func answerOldest() {
        guard !waiting.isEmpty else { return }
        let (request, answer) = waiting.removeFirst()
        answer.resume(returning: Data(Self.answer(to: request).utf8))
    }

    private static func answer(to request: URLRequest) -> String {
        let url = request.url!
        switch (url.host, url.path) {
        case ("accounts.spotify.com", _):
            // The hour is up at once, so each next use of the sign-in asks for a new token.
            return #"{"access_token":"access","expires_in":0,"refresh_token":"refresh"}"#
        case ("api.spotify.com", _): return #"{"id":"ruth","display_name":"Ruth"}"#
        // The song has no timed lyrics.
        case ("lrclib.net", _): return "[]"
        case ("api.reccobeats.com", "/v1/track/search"):
            let title = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "searchText" }!.value!
            return #"{"content":[{"id":"t1","trackTitle":"\#(title)","artists":[{"name":"\#(Song.artist)"}],"durationMs":200000}]}"#
        case ("api.reccobeats.com", "/v1/audio-features"): return #"{"content":[]}"#
        case ("music.invalid", _): return "saved"
        default: fatalError("no service answers \(url)")
        }
    }

    /// The names the cases' songs share.
    enum Song {
        static let artist = "Newton"
    }
}

/// Apple Music, which has every song and takes its time to save a playlist.
@MainActor
final class MusicLibrary: AppleMusicLibrary {
    let web: Web
    init(web: Web) { self.web = web }

    func search(title: String) async throws -> [AppleMusicTrack] { [AppleMusicTrack(id: "1", title: title, artist: Web.Song.artist, duration: 200)] }
    func tracks(ids: [String]) async throws -> [AppleMusicTrack] { [] }
    func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist {
        _ = await web.data(for: URLRequest(url: URL(string: "https://music.invalid/playlist")!))
        return AppleMusicPlaylist(id: "p1")
    }
}

/// The phone's calendar, which the person can keep the app out of.
@MainActor
final class PhoneCalendar: CalendarWriting {
    var hasAccess = true
    func requestAccess() async -> Bool { hasAccess }
    func save(_ entry: CalendarEntry, replacing id: String?) throws -> String { id ?? UUID().uuidString }
    func remove(_ id: String) {}
}
