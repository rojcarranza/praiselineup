import ChordKit
import Domain
import Foundation

/// LRCLIB (lrclib.net): a free, public library of timed lyrics that people post, read with no key and no sign-in. A search sends the recording's
/// title and artist, nothing else, and answers with each song's lyrics as LRC text (`TimedLyrics`).
enum LRCLib {
    /// What a search can end in, besides the lyrics.
    enum Failure: Error, Equatable {
        /// The service could not be reached or answered with an error.
        case unreachable
        /// It answered, and none of its songs is this recording with timed lyrics.
        case noTimedLyrics
    }

    /// The recording the lyrics are wanted for: what the Listen picks hold. `duration` is the pick's length in seconds, when the pick has one.
    struct Recording: Equatable {
        var title: String
        var artist: String
        var duration: TimeInterval?

        /// Letters only, lower case: how titles and performers are compared.
        static func plain(_ text: String?) -> String { (text ?? "").lowercased().filter(\.isLetter) }
        /// The first performer, as Spotify joins a recording's performers with a comma (or an ampersand).
        var firstPerformer: String { Self.plain(artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first) }
    }

    static func request(for recording: Recording) -> URLRequest {
        var c = URLComponents(string: "https://lrclib.net/api/search")!
        c.queryItems = [.init(name: "track_name", value: recording.title), .init(name: "artist_name", value: recording.artist)]
        var request = URLRequest(url: c.url!, timeoutInterval: 15)
        // LRCLIB asks every client to say which app it is.
        request.setValue("PraiseLineup (iOS)", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// The timed lyrics of the best match among a search answer's songs: one whose title is this recording's, preferring the same performer
    /// and, when the length is known, the closest length. nil when none has timed lyrics.
    static func lyrics(from data: Data, for recording: Recording) -> TimedLyrics? {
        struct Song: Decodable {
            var trackName: String?
            var artistName: String?
            var duration: Double?
            var syncedLyrics: String?
        }
        guard let songs = try? JSONDecoder().decode([Song].self, from: data) else { return nil }
        func plain(_ text: String?) -> String { Recording.plain(text) }
        let title = plain(recording.title)
        guard !title.isEmpty else { return nil }
        let firstArtist = recording.firstPerformer
        var best: (score: Double, lyrics: TimedLyrics)?
        for song in songs {
            let name = plain(song.trackName)
            guard !name.isEmpty, name == title || name.hasPrefix(title) || title.hasPrefix(name),
                let text = song.syncedLyrics, let lyrics = TimedLyrics(lrc: text)
            else { continue }
            var score = name == title ? 2.0 : 0
            if !firstArtist.isEmpty, plain(song.artistName).contains(firstArtist) { score += 4 }
            if let wanted = recording.duration, let length = song.duration { score += max(0, 3 - abs(wanted - length) / 5) }
            if best == nil || score > best!.score { best = (score, lyrics) }
        }
        return best?.lyrics
    }

    /// Looks the recording up. `send` is the network, so a test hands it an answer.
    static func lyrics(
        for recording: Recording, send: (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.keepingNoAnswers.data(for: $0) }
    ) async throws -> TimedLyrics {
        let data: Data
        do {
            let (body, response) = try await send(request(for: recording))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.unreachable }
            data = body
        } catch {
            throw Failure.unreachable
        }
        guard let lyrics = lyrics(from: data, for: recording) else { throw Failure.noTimedLyrics }
        return lyrics
    }
}
