import ChordKit
import Domain
import Foundation

/// The places of a date's songs: the ids the server gives the songs of a setlist, by which a save, a tempo, a key, a ready mark and a note name them.
extension SavedState {
    /// The server's lineup song ids, written onto the lineup the app has, matched by song and order.
    mutating func adoptLineupIDs(_ d: DateDTO, for serviceID: String) {
        guard var lineup = lineups?[serviceID] else { return }
        let theirs = d.songs.sorted { $0.position < $1.position }
        for (i, s) in theirs.enumerated() where lineup.entries.indices.contains(i) && lineup.entries[i].songID == s.songID.uuidString {
            lineup.entries[i].lineupSongID = s.id.uuidString
        }
        lineups?[serviceID] = lineup
    }

    /// Takes the songs of a date's setlist from the answer to a setlist sent again, which another leader may have changed since the server took
    /// it: the next change here must not undo theirs. A song's key, tempo and time stay until this phone reads the date, since a key counts from
    /// a name the answer does not have. A setlist edited here again waits as a save of its own, and stays.
    mutating func takeSetlist(from dto: DateDTO, answering save: UnansweredSave) {
        let id = dto.id.uuidString
        guard sync?.outbox.waiting.contains(.lineup(id)) == false, var lineup = lineups?[id] else { return adoptLineupIDs(dto, for: id) }
        let sent = save.setlistSongs
        for theirs in dto.songs { if let said = sent.first(where: { $0.songID == theirs.songID }) { settle(theirs, said: said, on: id) } }
        var mine = lineup.entries
        lineup.entries = apply(dto).1.entries.map { theirs in
            guard let i = mine.firstIndex(where: { $0.songID == theirs.songID }) else { return theirs }
            var entry = mine.remove(at: i)
            (entry.note, entry.links, entry.set, entry.lineupSongID) = (theirs.note, theirs.links, theirs.set, theirs.lineupSongID)
            return entry
        }
        lineups?[id] = lineup
    }

    /// A setlist sent again said `said` of a song, and the server holds `theirs`. A key or tempo that waits to go on its own as well went with
    /// that setlist, so where another leader saved a newer one since, sending it now would undo theirs.
    private mutating func settle(_ theirs: LineupSongDTO, said: LineupSongBody, on date: String) {
        let id = theirs.songID.uuidString
        guard let held = lineups?[date]?.entries.first(where: { $0.songID == id }) else { return }
        if said.tempo == held.bpm, theirs.tempo != said.tempo { sync?.move(.discard { $0 == .tempo(date, id) }) }
        guard let key = said.key, said.songVersion == catalogVersion(of: id) else { return }
        if let now = held.key, KeyNames.index(of: serverKey(now, of: id)) == KeyNames.index(of: key) {
            if KeyNames.index(of: theirs.key) != KeyNames.index(of: key) { sync?.move(.discard { $0 == .key(date, id) }) }
        } else {
            followKeyName(of: id, on: date, sent: key, held: theirs.key)
        }
    }

    /// The date whose setlist here has a song at this place on the server.
    func date(holding lineupSongID: String) -> String? {
        lineups?.first { $0.value.entries.contains { $0.lineupSongID == lineupSongID } }?.key
    }

    /// Takes the places a date's songs have on the server now, after it refused a change that named one it no longer has. A song another
    /// leader took out and put back has a new one. A song they only took out has none: it loses the old one, so that it goes back in as a new
    /// song, only while an edit of the setlist made here waits, since the last save of a setlist wins (PRD 6.6 rule 21). A setlist held as
    /// published has no such edit, and its save would put the song back in front of the team.
    mutating func takeSongPlaces(from dto: DateDTO) {
        let id = dto.id.uuidString
        guard var lineup = lineups?[id] else { return }
        let theirs = Set(dto.songs.map(\.id.uuidString))
        let named = Set(lineup.entries.compactMap(\.lineupSongID))
        var free = dto.songs.filter { !named.contains($0.id.uuidString) }
        let editWaits = hasPending(.lineup(id)) && services?.first { $0.id == id }?.lineup.keepsPublishedOnSend == false
        for i in lineup.entries.indices {
            guard let old = lineup.entries[i].lineupSongID, !theirs.contains(old) else { continue }
            if let back = free.firstIndex(where: { $0.songID.uuidString == lineup.entries[i].songID }) {
                lineup.entries[i].lineupSongID = free.remove(at: back).id.uuidString
            } else if editWaits {
                lineup.entries[i].lineupSongID = nil
            }
        }
        lineups?[id] = lineup
    }

    /// Takes songs that are no longer in the library out of a date's setlist.
    mutating func takeOut(_ songIDs: Set<String>, of id: String) { lineups?[id]?.entries.removeAll { songIDs.contains($0.songID) } }
}
