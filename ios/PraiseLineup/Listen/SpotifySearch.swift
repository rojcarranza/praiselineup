import Foundation

/// One recording Spotify found for a song, or the one a song remembers.
struct SpotifyTrack: Codable, Equatable, Identifiable {
    var uri: String
    var title: String
    var artist: String
    /// The track's length in seconds, when Spotify's answer gave it; chord timing uses it to tell versions of one song apart.
    var duration: TimeInterval?
    var id: String { uri }

    /// The plain https address of this track, for Open in Spotify.
    var link: URL? { SpotifyListen.parse(uri) }
}

/// Search for the song's recording (Web API Search: at most 10 results, which is Spotify's cap in development mode).
enum SpotifySearch {
    static let limit = 10

    static func request(title: String, token: String) -> URLRequest {
        var c = URLComponents(string: "https://api.spotify.com/v1/search")!
        c.queryItems = [
            .init(name: "q", value: title.trimmingCharacters(in: .whitespacesAndNewlines)), .init(name: "type", value: "track"),
            .init(name: "limit", value: String(limit)),
        ]
        return SpotifyRequests.bearer(c.url!, token: token)
    }

    /// The tracks in a search answer, with the performer's names joined, in the order Spotify ranks them.
    static func tracks(from data: Data) -> [SpotifyTrack] {
        struct Answer: Decodable {
            struct Item: Decodable {
                struct Artist: Decodable { var name: String }
                var uri: String?
                var name: String?
                var artists: [Artist]?
                // The key Spotify sends.
                // swift-format-ignore: AlwaysUseLowerCamelCase
                var duration_ms: Double?
            }
            struct Tracks: Decodable { var items: [Item?] }
            var tracks: Tracks?
        }
        let items = (try? JSONDecoder().decode(Answer.self, from: data))?.tracks?.items ?? []
        return items.compactMap { item -> SpotifyTrack? in
            guard let item, let uri = item.uri, uri.hasPrefix("spotify:track:"), let name = item.name else { return nil }
            return SpotifyTrack(
                uri: uri, title: name, artist: (item.artists ?? []).map(\.name).joined(separator: ", "), duration: item.duration_ms.map { $0 / 1000 })
        }
        .prefix(limit).map { $0 }
    }
}
