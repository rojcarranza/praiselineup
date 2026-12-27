import Domain
import Foundation

/// One album or single Apple Music lists under an artist (PRD 6.3, "New releases from the artists in your group's songs").
struct ArtistRelease: Equatable, Identifiable {
    enum Kind: Equatable { case single, album }
    var id: String
    var title: String
    var artist: String
    var date: Date
    var kind: Kind
    /// Where it opens in Apple Music.
    var url: URL?
}

/// The Apple Music catalog's releases of one artist. The catalog is public: this reads no part of the person's library and sends only the artist's name.
@MainActor
protocol AppleMusicReleases: AnyObject {
    /// The catalog's latest release, albums and singles of the artist whose name is this; none when Apple Music has no such artist.
    func releases(ofArtist name: String) async throws -> [ArtistRelease]
}

/// The artists of a group's songs and which of their releases are new.
enum ArtistReleases {
    /// How far back a release still counts as new.
    static let recentDays = 90
    /// At most this many artists are asked about, the ones with the most songs first, to keep one visit to a few requests.
    static let artistLimit = 12

    /// Names in a song's artist line that name nobody to look up.
    private static let nobody: Set<String> = ["traditional", "trad", "unknown", "anonymous", "public domain", "various", "various artists"]

    /// The artists behind a group's songs, most songs first and then by name. A song's artist line holds writers and performers ("Chris Tomlin,
    /// Louie Giglio"), so it is split on commas, ";" and "feat."; "&" and "and" stay, since they join one band's name ("Shane & Shane").
    /// "Traditional" and the like are left out.
    static func artists(in songs: [Song]) -> [String] {
        var count: [String: Int] = [:]
        var name: [String: String] = [:]
        for song in songs {
            for artist in names(in: song.artist) {
                let key = artist.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                count[key, default: 0] += 1
                if name[key] == nil { name[key] = artist }
            }
        }
        let ranked = count.keys.sorted { count[$0]! != count[$1]! ? count[$0]! > count[$1]! : $0 < $1 }
        return ranked.prefix(artistLimit).compactMap { name[$0] }
    }

    static func names(in line: String) -> [String] {
        split(line, on: #"\s*(?:,|;|\bfeat\b\.?|\bfeaturing\b)\s*"#)
    }

    /// The artists a joint credit names, for when the catalog has no artist by the whole credit: "Matt Maher & Jenn Johnson" gives both.
    /// Only pieces of two or more words count, so "Matt Maher & Friends" gives "Matt Maher" and never a catalog artist called "Friends";
    /// a name that is not a joint credit gives none.
    static func pieces(of name: String) -> [String] {
        let parts = split(name, on: #"\s*(?:/|&|\+|\band\b|\bwith\b)\s*"#)
        guard parts.count > 1 else { return [] }
        return parts.filter { $0.split(whereSeparator: \.isWhitespace).count > 1 }
    }

    private static func split(_ line: String, on separators: String) -> [String] {
        let spaced = line.replacingOccurrences(of: separators, with: "|", options: [.regularExpression, .caseInsensitive])
        var seen = Set<String>()
        return spaced.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { part in
            !part.isEmpty && !nobody.contains(part.lowercased()) && seen.insert(part.lowercased()).inserted
        }
    }

    /// The releases from the last `recentDays` days, newest first, each once (an album and its single share a title: the album stays, even when the single came out later).
    static func recent(_ releases: [ArtistRelease], now: Date, calendar: Calendar = .current) -> [ArtistRelease] {
        guard let from = calendar.date(byAdding: .day, value: -recentDays, to: now) else { return [] }
        var seen = Set<String>()
        return
            releases
            .filter { $0.date >= from && $0.date <= now }
            .sorted { $0.kind != $1.kind ? $0.kind == .album : $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
            .filter { seen.insert($0.id).inserted && seen.insert("\(SetlistPlaylist.plainTitle($0.title))|\($0.artist.lowercased())").inserted }
            .sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
    }

    /// The artist the catalog means by a name: the first result with the same name, otherwise none, so "Hillsong" never finds "Hillsong United".
    static func sameArtist(_ names: [String], as wanted: String) -> Int? {
        let plain = SetlistPlaylist.plainTitle(wanted)
        return names.firstIndex { SetlistPlaylist.plainTitle($0) == plain }
    }
}

/// What one visit found.
struct NewReleases: Equatable {
    var releases: [ArtistRelease]
    var artistsChecked: Int
    /// Artists Apple Music could not be asked about.
    var failed: Int
}

struct NewReleasesLoader {
    let source: AppleMusicReleases
    var now: Date = Date()

    /// Asks about each artist in turn, by the whole name first and, when that finds nothing, by each of its pieces. One artist failing does
    /// not hide the others; when every one fails, the visit fails.
    @MainActor func load(artists: [String]) async throws -> NewReleases {
        var found: [ArtistRelease] = []
        var failed = 0
        var lastError: Error?
        for artist in artists {
            do { found += try await releases(of: artist) } catch is CancellationError { throw CancellationError() } catch {
                failed += 1
                lastError = error
            }
        }
        if let lastError, failed == artists.count { throw lastError }
        return NewReleases(releases: ArtistReleases.recent(found, now: now), artistsChecked: artists.count, failed: failed)
    }

    @MainActor private func releases(of artist: String) async throws -> [ArtistRelease] {
        try Task.checkCancellation()
        let whole = try await source.releases(ofArtist: artist)
        let pieces = ArtistReleases.pieces(of: artist)
        guard whole.isEmpty, !pieces.isEmpty else { return whole }
        var found: [ArtistRelease] = []
        for piece in pieces {
            try Task.checkCancellation()
            found += try await source.releases(ofArtist: piece)
        }
        return found
    }
}
