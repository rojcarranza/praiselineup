import Foundation

/// One song in a service's lineup with what the leader set for that Sunday (PRD 6.1 D): a key, tempo, time and note that are
/// this lineup's own. nil means the song's own value; the song in the library is never changed by a lineup.
struct LineupEntry: Hashable, Codable, Identifiable {
    var songID: String
    var key: String?
    var bpm: Int?
    var time: String?
    var note: String?
    /// The server's id for this song in this lineup, once the lineup has been saved there; ready marks and "Save for team" name it.
    var lineupSongID: String?
    var id: String { songID }
}

/// A service's lineup: its songs in order, the leader's script note and a reference link (wireframe screen 8).
struct Lineup: Hashable, Codable {
    var entries: [LineupEntry] = []
    var scriptNote: String?
    var link: String?

    var songIDs: [String] { entries.map(\.songID) }
    func contains(_ songID: String) -> Bool { entries.contains { $0.songID == songID } }
}

/// One saved version of a song, kept on this device for the song editor's revision history (PRD 6.1 B).
struct SongRevision: Hashable, Codable, Identifiable {
    var date: Date
    var song: Song
    var id: Date { date }
}

extension SampleChurch {
    /// This Sunday's lineup as the design's sample data shows it, with Anna's script note.
    static let defaultLineup = Lineup(entries: lineup.map { LineupEntry(songID: $0) }, scriptNote: scriptNote.text)
}
