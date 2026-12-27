import Foundation

// The owner's side of the licensed catalog (library layer 3, PLS-310): the owner's /admin/catalog routes, which only the owner reaches.

/// One song of the licensed catalog as the owner's page lists it (`GET admin/catalog/songs`), ended licences included.
struct AdminCatalogSongDTO: Codable, Hashable, Identifiable {
    var id: UUID
    var title: String
    var artist: String
    var writers: String
    var copyright: String
    var publisher: String
    var ccliSongNumber: String?
    var chordpro: String
    var key: String
    var tempo: Int?
    var timeSignature: String
    var licensor: String?
    /// The owner's own note of which licence covers the song, such as an agreement or invoice number. Churches never see it.
    var licenceReference: String?
    var licensedFrom: Date?
    var licensedUntil: Date?

    /// Whether churches are offered it at `now`: its licence has started and has not ended.
    func isRunning(at now: Date) -> Bool {
        (licensedFrom.map { $0 <= now } ?? true) && (licensedUntil.map { $0 > now } ?? true)
    }
}

/// What the owner sends to add a catalog song (`POST admin/catalog/songs`) or change one (`PUT admin/catalog/songs/{id}`). The server
/// refuses a song without a licensor or a copyright line, and an end before the start.
struct CatalogSongBody: Encodable, Equatable {
    var title: String
    var artist: String
    var writers: String
    var copyright: String
    var publisher: String
    var ccliSongNumber: String?
    var chordpro: String
    var key: String
    var tempo: Int?
    var timeSignature: String?
    var licensor: String
    var licenceReference: String
    var licensedFrom: Date?
    var licensedUntil: Date?

    /// The song as the server holds it, to send back with one thing changed.
    init(_ song: AdminCatalogSongDTO) {
        title = song.title
        artist = song.artist
        writers = song.writers
        copyright = song.copyright
        publisher = song.publisher
        ccliSongNumber = song.ccliSongNumber
        chordpro = song.chordpro
        key = song.key
        tempo = song.tempo
        timeSignature = song.timeSignature
        licensor = song.licensor ?? ""
        licenceReference = song.licenceReference ?? ""
        licensedFrom = song.licensedFrom
        licensedUntil = song.licensedUntil
    }

    /// A new catalog song read from a pasted chart, the way the song editor reads one: the title, artist, key, tempo, time, copyright and
    /// CCLI number come from the chart's own lines. nil while the chart has no title or no chords.
    init?(chart text: String, licensor: String, licenceReference: String, until: Date?) {
        let read = SongImport.textCandidate(url: URL(fileURLWithPath: "catalog.cho"), kind: .chordPro, text: text, emptyProblem: "")
        guard let song = read.song else { return nil }
        let meta = song.chart.meta
        title = song.title
        artist = meta["artist"] ?? ""
        // The credits a church sees under the chart start with this field, so it names whoever the chart does.
        writers = song.writersLine ?? ""
        copyright = meta["copyright"] ?? ""
        publisher = ""
        ccliSongNumber = read.ccliNumber
        chordpro = song.chordPro
        key = song.key
        tempo = read.tempo
        timeSignature = read.time
        self.licensor = licensor.trimmingCharacters(in: .whitespacesAndNewlines)
        self.licenceReference = licenceReference.trimmingCharacters(in: .whitespacesAndNewlines)
        licensedFrom = nil
        licensedUntil = until
    }

    /// What the server needs before it takes the song: a licensor and a copyright line. English only, like the owner's admin page it
    /// shows on (`ALLOWED_FILES` in ios/Tools/test_dutch_words.py).
    var missing: [String] {
        var gaps: [String] = []
        if licensor.isEmpty { gaps.append("who it is licensed from") }
        if copyright.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { gaps.append("a {copyright} line in the chart") }
        return gaps
    }
}
