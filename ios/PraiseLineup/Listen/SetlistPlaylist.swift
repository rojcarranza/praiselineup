import Foundation

/// A date's setlist as an Apple Music playlist in the person's own library (PLS-333): its songs in the order the setlist shows them, set by
/// set, each with the leader's links that can name its recording.
struct SetlistPlaylist: Equatable {
    struct Entry: Equatable {
        var songID: String
        var title: String
        /// The lineup song's reference links (PLS-302), as stored.
        var links: [String]?
    }

    /// Where a song's recording in the playlist came from, in the order they are tried.
    enum Source: Equatable {
        /// The Apple Music link the leader put on the song in this setlist.
        case leaderLink
        /// The recording this person picked for the song in Listen on this device.
        case yourPick
        /// Apple Music's best match for the song's title.
        case title
    }

    /// One song of the setlist and the recording the playlist has for it; nil when Apple Music has none.
    struct Row: Equatable, Identifiable {
        var songID: String
        var title: String
        var track: AppleMusicTrack?
        var source: Source?
        var id: String { songID }
    }

    struct Result: Equatable {
        var playlist: AppleMusicPlaylist
        var rows: [Row]
        /// The playlist made for this date before was changed, rather than a new one made.
        var updated: Bool
        var found: Int { rows.filter { $0.track != nil }.count }
    }

    enum Failure: Error, Equatable {
        /// Apple Music had a recording for none of the songs, so no playlist was made.
        case nothingFound
    }

    var serviceID: String
    var name: String
    var description: String
    var entries: [Entry]

    /// The playlist of one date: its lineup set by set, each song by its title in the library; a song removed from the library is left out.
    /// Named after the group and the date ("New Life Church · Sun 15 Nov"), so each date's playlist is its own.
    static func of(_ service: Service, lineup: Lineup, group: String, title: (String) -> String?) -> SetlistPlaylist {
        let entries = lineup.ordered(bySets: service.setCount).compactMap { entry in
            title(entry.songID).map { Entry(songID: entry.songID, title: $0, links: entry.links) }
        }
        return SetlistPlaylist(serviceID: service.id, name: "\(group) · \(service.shortDate)",
                               description: String(localized: "The setlist of \(group) for \(service.longDate), made in PraiseLineup."), entries: entries)
    }

    /// The search result that is the song itself: the first whose title is the song's, leaving out what Apple adds in brackets or after a dash
    /// ("Holy, Holy, Holy (Live)"); otherwise Apple's first result.
    static func bestMatch(_ results: [AppleMusicTrack], for title: String) -> AppleMusicTrack? {
        let wanted = plainTitle(title)
        return results.first { plainTitle($0.title) == wanted } ?? results.first
    }

    /// A title in lower case without accents, punctuation, a bracketed part or what follows " - ".
    static func plainTitle(_ title: String) -> String {
        var text = title.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        if let dash = text.range(of: " - ") { text = String(text[..<dash.lowerBound]) }
        text = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let kept = text.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }
}

extension ReferenceLink {
    /// The Apple Music catalog id of the song a link names: a song page (`/us/song/way-maker/1458541418`) or a track on an album page
    /// (`?i=1458541418`). nil for an album, artist or playlist, and for the other services.
    var appleMusicSongID: String? {
        guard service == .appleMusic else { return nil }
        func isID(_ text: String) -> Bool { !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber } }
        if let track = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "i" })?.value, isID(track) {
            return track
        }
        let path = url.pathComponents
        guard let song = path.firstIndex(of: "song"), song < path.count - 1, let last = path.last, isID(last) else { return nil }
        return last
    }
}

/// The playlist this device made for each date, by the date's id, so making it again changes that playlist rather than adding another.
/// Kept on this device only, like the picks in Listen.
struct RememberedPlaylists {
    private static let prefix = "appleMusicPlaylist."
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func id(for serviceID: String) -> String? { defaults.string(forKey: Self.prefix + serviceID) }

    func set(_ id: String?, for serviceID: String) {
        if let id { defaults.set(id, forKey: Self.prefix + serviceID) } else { defaults.removeObject(forKey: Self.prefix + serviceID) }
    }

    /// Forgets every date's playlist; a launch that starts from an empty store (`-plResetStore`) does, so a test starts with none made.
    func forgetAll() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.prefix) { defaults.removeObject(forKey: key) }
    }
}

/// Makes or updates a date's playlist with one tap: for each song, the leader's Apple Music link, else this person's pick in Listen, else
/// Apple Music's best match for the title. The songs go in the setlist's order; a song with no recording is listed and left out.
@MainActor
struct SetlistPlaylistMaker {
    let library: AppleMusicLibrary
    var recordings = RememberedRecordings()
    var playlists = RememberedPlaylists()

    func make(_ setlist: SetlistPlaylist) async throws -> SetlistPlaylist.Result {
        var rows = setlist.entries.map { SetlistPlaylist.Row(songID: $0.songID, title: $0.title) }
        let linked = setlist.entries.map { entry in ReferenceLink.links(entry.links).lazy.compactMap(\.appleMusicSongID).first }
        // One catalog request for every linked song; a song the person's country does not have falls through to the next way.
        var seen: Set<String> = []
        let wanted = linked.compactMap { $0 }.filter { seen.insert($0).inserted }
        var catalog: [String: AppleMusicTrack] = [:]
        for track in wanted.isEmpty ? [] : try await library.tracks(ids: wanted) { catalog[track.id] = track }
        for i in rows.indices {
            if let id = linked[i], let track = catalog[id] {
                rows[i].track = track; rows[i].source = .leaderLink
            } else if let pick = recordings.appleTrack(for: rows[i].songID) {
                rows[i].track = pick; rows[i].source = .yourPick
            } else if let match = SetlistPlaylist.bestMatch(try await library.search(title: rows[i].title), for: rows[i].title) {
                rows[i].track = match; rows[i].source = .title
            }
        }
        let trackIDs = rows.compactMap(\.track?.id)
        guard !trackIDs.isEmpty else { throw SetlistPlaylist.Failure.nothingFound }
        let earlier = playlists.id(for: setlist.serviceID)
        let saved = try await library.savePlaylist(replacing: earlier, name: setlist.name, description: setlist.description, trackIDs: trackIDs)
        playlists.set(saved.id, for: setlist.serviceID)
        return SetlistPlaylist.Result(playlist: saved, rows: rows, updated: earlier != nil && earlier == saved.id)
    }
}
