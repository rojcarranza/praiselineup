import Foundation

/// Listen (PLS-64 piece one): the song opens in the Spotify app, so a person can hear it and copy it. No Spotify account is shared with the app
/// and nothing about Spotify reaches the server: a title search needs no sign-in, and a Spotify link a person pastes is kept on this device only.
enum SpotifyListen {
    /// Where Listen goes for a song: the pasted link when this device has one, otherwise a Spotify search for the title.
    /// An https open.spotify.com address opens the Spotify app when it is installed and the browser when it is not.
    static func url(title: String, remembered: URL?) -> URL {
        if let remembered { return remembered }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "open.spotify.com"
        // The title sits in the path, where a space is %20 (a query's "+" would be read as a plus sign).
        parts.percentEncodedPath = "/search/" + (title.trimmingCharacters(in: .whitespacesAndNewlines)
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#")))
            ?? "")
        return parts.url ?? URL(string: "https://open.spotify.com")!
    }

    /// A Spotify track, album, playlist, artist or episode as pasted from the share sheet (an open.spotify.com link, with or without a
    /// region segment or a ?si= tracker) or as a spotify: address. Returns the plain https address, or nil for anything else.
    static func parse(_ text: String) -> URL? {
        let kinds: Set<String> = ["track", "album", "playlist", "artist", "episode"]
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isID: (String) -> Bool = { !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }
        var kind: String?, id: String?
        if text.lowercased().hasPrefix("spotify:") {
            let p = text.split(separator: ":").map(String.init)
            if p.count == 3 { kind = p[1].lowercased(); id = p[2] }
        } else if let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.lowercased() == "open.spotify.com" {
            var p = url.pathComponents.filter { $0 != "/" }
            if let first = p.first, first.hasPrefix("intl-") { p.removeFirst() }
            if p.count == 2 { kind = p[0].lowercased(); id = p[1] }
        }
        guard let kind, kinds.contains(kind), let id, isID(id) else { return nil }
        return URL(string: "https://open.spotify.com/\(kind)/\(id)")
    }
}

/// The Spotify link each song remembers, kept on this device (UserDefaults) and never synced.
struct RememberedRecordings {
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ songID: String) -> String { "spotifyLink.\(songID)" }

    func link(for songID: String) -> URL? {
        defaults.string(forKey: key(songID)).flatMap(SpotifyListen.parse)
    }

    private func trackKey(_ songID: String) -> String { "spotifyTrack.\(songID)" }

    /// The recording this device picked from the search results for the song, if any.
    func track(for songID: String) -> SpotifyTrack? {
        defaults.data(forKey: trackKey(songID)).flatMap { try? JSONDecoder().decode(SpotifyTrack.self, from: $0) }
    }

    func setTrack(_ track: SpotifyTrack?, for songID: String) {
        if let track, let data = try? JSONEncoder().encode(track) { defaults.set(data, forKey: trackKey(songID)) } else { defaults.removeObject(forKey: trackKey(songID)) }
    }

    /// The Spotify track the in-app player plays for the song: the picked one, otherwise a pasted track link.
    func playableURI(for songID: String) -> String? {
        if let track = track(for: songID) { return track.uri }
        guard let parts = link(for: songID)?.pathComponents, parts.count == 3, parts[1] == "track" else { return nil }
        return "spotify:track:\(parts[2])"
    }

    private func appleKey(_ songID: String) -> String { "appleMusicTrack.\(songID)" }

    /// The Apple Music recording this device picked for the song, if any (one pick per service).
    func appleTrack(for songID: String) -> AppleMusicTrack? {
        defaults.data(forKey: appleKey(songID)).flatMap { try? JSONDecoder().decode(AppleMusicTrack.self, from: $0) }
    }

    func setAppleTrack(_ track: AppleMusicTrack?, for songID: String) {
        if let track, let data = try? JSONEncoder().encode(track) { defaults.set(data, forKey: appleKey(songID)) } else { defaults.removeObject(forKey: appleKey(songID)) }
    }

    func set(_ url: URL?, for songID: String) {
        if let url { defaults.set(url.absoluteString, forKey: key(songID)) } else { defaults.removeObject(forKey: key(songID)) }
    }
}
