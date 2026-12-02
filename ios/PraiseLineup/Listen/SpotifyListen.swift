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

/// The device-only keys Listen keeps under a song's or a date's id, and the answers it keeps about recordings. A rename of that id (a song's
/// or date's first save gives it the server's id) moves them in this one step, so a saved recording, a pasted link, a sing-along pick or a
/// playlist is not left under an id nothing reads. The one place to extend when a new key is added per song or per date.
enum DeviceKeys {
    static let songPrefixes = ["spotifyLink.", "spotifyTrack.", "appleMusicTrack.", "spotifySingAlong.", "appleMusicSingAlong.", "listenMode."]
    static let datePrefixes = ["appleMusicPlaylist."]
    /// Kept whole, by recording rather than by id, so a rename leaves them: each recording's tempo, and the recording found for a song by its
    /// lineup link or its title and artist.
    static let recordingKeys = [RecordingTempo.Store.key, RecordingFinder.Store.key]

    /// Moves every key named by a song id. A key already kept under the new id stays as it is; the old one goes either way, except under
    /// a bundled starter's id, which Just me and other groups still show: those keys are copied, so the starter keeps its picks.
    static func renameSong(from old: String, to new: String, in defaults: UserDefaults) {
        move(songPrefixes, from: old, to: new, in: defaults, keepOld: SampleChurch.bundled.contains { $0.id == old })
    }

    /// Moves every key named by a date id.
    static func renameDate(from old: String, to new: String, in defaults: UserDefaults) { move(datePrefixes, from: old, to: new, in: defaults) }

    /// Forgets every key named by a song or a date id, and the answers kept about recordings. Erasing this device does (`ChurchStore.wipe`):
    /// a starter song has the same id on every start, so a pick kept under it would come back after Start over. So does a launch that starts
    /// from an empty store (`-plResetStore`, as the UI tests launch), so a test starts with no pasted link, pick, playlist or kept tempo,
    /// however an earlier run on the same simulator ended.
    static func forgetAll(in defaults: UserDefaults) {
        let prefixes = songPrefixes + datePrefixes
        for key in defaults.dictionaryRepresentation().keys where prefixes.contains(where: key.hasPrefix) { defaults.removeObject(forKey: key) }
        for key in recordingKeys { defaults.removeObject(forKey: key) }
    }

    private static func move(_ prefixes: [String], from old: String, to new: String, in defaults: UserDefaults, keepOld: Bool = false) {
        guard old != new else { return }
        for prefix in prefixes {
            guard let value = defaults.object(forKey: prefix + old) else { continue }
            if defaults.object(forKey: prefix + new) == nil { defaults.set(value, forKey: prefix + new) }
            if !keepOld { defaults.removeObject(forKey: prefix + old) }
        }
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

    // MARK: The sing-along pick (PLS-490): a second pick per song and per service, and which of the two played last. Device only, never synced.

    private func singAlongKey(_ songID: String) -> String { "spotifySingAlong.\(songID)" }
    private func appleSingAlongKey(_ songID: String) -> String { "appleMusicSingAlong.\(songID)" }
    private func modeKey(_ songID: String) -> String { "listenMode.\(songID)" }

    /// The Spotify sing-along version this device picked for the song, if any.
    func singAlongTrack(for songID: String) -> SpotifyTrack? {
        defaults.data(forKey: singAlongKey(songID)).flatMap { try? JSONDecoder().decode(SpotifyTrack.self, from: $0) }
    }

    func setSingAlongTrack(_ track: SpotifyTrack?, for songID: String) {
        if let track, let data = try? JSONEncoder().encode(track) { defaults.set(data, forKey: singAlongKey(songID)) } else { defaults.removeObject(forKey: singAlongKey(songID)) }
    }

    /// The Apple Music sing-along version this device picked for the song, if any.
    func appleSingAlongTrack(for songID: String) -> AppleMusicTrack? {
        defaults.data(forKey: appleSingAlongKey(songID)).flatMap { try? JSONDecoder().decode(AppleMusicTrack.self, from: $0) }
    }

    func setAppleSingAlongTrack(_ track: AppleMusicTrack?, for songID: String) {
        if let track, let data = try? JSONEncoder().encode(track) { defaults.set(data, forKey: appleSingAlongKey(songID)) } else { defaults.removeObject(forKey: appleSingAlongKey(songID)) }
    }

    /// The version the person chose last for the song; the recording until they choose the sing-along one.
    func mode(for songID: String) -> RecordingMode {
        defaults.string(forKey: modeKey(songID)).flatMap(RecordingMode.init) ?? .recording
    }

    func setMode(_ mode: RecordingMode, for songID: String) {
        if mode == .recording { defaults.removeObject(forKey: modeKey(songID)) } else { defaults.set(mode.rawValue, forKey: modeKey(songID)) }
    }

    /// The Spotify track a pick of this mode plays: the recording's, which also takes a pasted link, or the sing-along version's.
    func playableURI(for songID: String, mode: RecordingMode) -> String? {
        switch mode {
        case .recording: playableURI(for: songID)
        case .singAlong: singAlongTrack(for: songID)?.uri
        }
    }

    /// The Spotify pick of this mode, for the Listen sheet.
    func track(for songID: String, mode: RecordingMode) -> SpotifyTrack? {
        mode == .recording ? track(for: songID) : singAlongTrack(for: songID)
    }

    /// Keeps `length` with the Spotify recording pick of `uri` only while that is still the song's pick: a length read for a pick the person
    /// has since replaced must not be given to the new pick.
    func keepLength(_ length: TimeInterval, ofTrack uri: String, for songID: String) {
        guard var now = track(for: songID), now.uri == uri else { return }
        now.duration = length
        setTrack(now, for: songID)
    }

    func setTrack(_ track: SpotifyTrack?, for songID: String, mode: RecordingMode) {
        mode == .recording ? setTrack(track, for: songID) : setSingAlongTrack(track, for: songID)
    }

    func appleTrack(for songID: String, mode: RecordingMode) -> AppleMusicTrack? {
        mode == .recording ? appleTrack(for: songID) : appleSingAlongTrack(for: songID)
    }

    func setAppleTrack(_ track: AppleMusicTrack?, for songID: String, mode: RecordingMode) {
        mode == .recording ? setAppleTrack(track, for: songID) : setAppleSingAlongTrack(track, for: songID)
    }

    /// Forgets the Spotify pick of this version. The recording's also clears a pasted link; a version that was the one chosen last goes back to the recording.
    func forgetSpotify(for songID: String, mode: RecordingMode) {
        setTrack(nil, for: songID, mode: mode)
        if mode == .recording { set(nil, for: songID) }
        resetModeIfChosen(mode, for: songID)
    }

    /// Forgets the Apple Music pick of this version.
    func forgetApple(for songID: String, mode: RecordingMode) {
        setAppleTrack(nil, for: songID, mode: mode)
        resetModeIfChosen(mode, for: songID)
    }

    private func resetModeIfChosen(_ mode: RecordingMode, for songID: String) {
        if self.mode(for: songID) == mode { setMode(.recording, for: songID) }
    }

    func set(_ url: URL?, for songID: String) {
        if let url { defaults.set(url.absoluteString, forKey: key(songID)) } else { defaults.removeObject(forKey: key(songID)) }
    }
}
