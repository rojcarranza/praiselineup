import ChordKit
import Domain
import Foundation

/// A corrected key name (`KeyCorrection`) on a song of the licensed catalog. The server moves every key that counts from the name in the save
/// that corrects it: the dates' and people's own. A key that waits here still counts from the name this phone read, so the phone corrects it
/// when it reads the new one (PRD 6.1 D). Every key it sends names the version of the song it counts from, and the server corrects one that
/// crossed a correction on its way. The phone leaves that one alone: by then the same key may be a leader's pick under the new name.
///
/// That holds only while every key held here counts from the held copy's name. `/changes` carries the keys and `catalog-songs` the names, so
/// `SyncEngine.pull` takes the two together and never one alone. proofs/tla/CatalogKeyName.tla states the orders this holds in.
extension SavedState {
    private func catalogSong(_ id: String) -> Song? { sync?.catalog.first { $0.id == id } }

    /// The version of a catalog song whose key name the dates' keys held here count from. nil for any other song.
    func catalogVersion(of id: String) -> Int? { catalogSong(id)?.licence?.version }

    /// The same for this person's own key, which is one for all their groups while each group reads the catalog for itself.
    func ownCatalogKeyVersion(of id: String) -> Int? { newestCatalogSong(id)?.licence?.version }

    private func newestCatalogSong(_ id: String) -> Song? {
        ([catalogSong(id)] + visibleParked.values.map { $0.rows.sync?.catalog.first { $0.id == id } }).compactMap(\.self)
            .max { ($0.licence?.version ?? 0) < ($1.licence?.version ?? 0) }
    }

    /// The version of each catalog song held here.
    var catalogVersions: [String: Int] {
        Dictionary((sync?.catalog ?? []).map { ($0.id, $0.licence?.version ?? 0) }, uniquingKeysWith: { $1 })
    }

    /// Whether the next change to go carries a key that counts from a catalog song's name.
    var sendsCatalogKeyNext: Bool {
        switch sync?.outbox.waiting.first {
        case .lineup(let date): lineups?[date]?.entries.contains { catalogSong($0.songID) != nil } == true
        case .key(_, let id): catalogSong(id) != nil
        case .prefs(let id): catalogSong(id) != nil && prefs[id]?.key != nil
        default: false
        }
    }

    /// Whether an answer holds a catalog song's key, which may count from a name this phone has not read. A key equal to the one held here may
    /// too: a leader can pick it again under the new name.
    func bringsCatalogKeys(_ c: ChangesDTO) -> Bool { !c.songsWithKeys.isDisjoint(with: catalogVersions.keys) }

    /// Whether a whole date list holds a catalog song's key other than the one held here. One that is equal changes nothing here, and `/changes`
    /// brings its date when it was picked under a name this phone has not read.
    func bringsOtherCatalogKeys(in dates: [DateDTO]) -> Bool {
        dates.contains { date in
            guard date.deletedAt == nil else { return false }
            let held = lineups?[date.id.uuidString]?.entries ?? []
            return date.songs.contains { row in
                let song = row.songID.uuidString
                return catalogSong(song) != nil && held.first { $0.songID == song }?.key != KeyNames.normalized(row.key)
            }
        }
    }

    /// Whether the owner saved a catalog song since the copies whose `versions` these are. A name corrected and taken back is the same name,
    /// so only the version tells. A song `versions` lacks has no key here that counts from another name.
    static func isCatalogSaved(_ catalog: [SongDTO], since versions: [String: Int]) -> Bool {
        catalog.contains { song in versions[song.id.uuidString].map { $0 != song.version } ?? false }
    }

    /// Puts the names the server sent on the copies held here and corrects the keys that wait, after the rest of the answer is in place.
    /// `lineups` and `prefs` are this phone's from before the answer. Which songs are offered changes only on a full refresh (`applyCatalog`,
    /// proofs/Rules/R32.lean), so a copy keeps its licence and whether it is listed.
    mutating func takeCatalogNames(
        _ songs: [SongDTO], in answer: ChangesDTO, over lineups: [String: Lineup], and prefs: [String: SongPrefs]
    ) {
        let dates = Dictionary(answer.sundays.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { $1 })
        for dto in songs {
            let id = dto.id.uuidString
            let theirs = song(from: dto)
            let ownCountsFrom = newestCatalogSong(id)
            let index = sync?.catalog.firstIndex { $0.id == id }
            let mine = index.flatMap { sync?.catalog[$0] }
            if let index, let mine {
                sync?.catalog[index].key = theirs.key
                sync?.catalog[index].chordPro = theirs.chordPro
                sync?.catalog[index].licence?.version = dto.version
                if let steps = KeyCorrection.steps(from: mine, to: theirs), steps != 0 {
                    for date in lineups.keys { correctCatalogKey(of: id, on: date, by: steps, in: theirs.key, read: dates[date], over: lineups[date]) }
                }
            }
            // A person's own key is one for all their groups, and each group reads the catalog for itself: the first to read the name moves it.
            if let ownCountsFrom, ownCountsFrom.licence?.version ?? 0 < dto.version, hasPendingPrefs(id), let own = prefs[id]?.key,
                let steps = KeyCorrection.steps(from: ownCountsFrom, to: theirs), steps != 0
            {
                self.prefs[id]?.key = KeyNames.corrected(own, by: steps, in: theirs.key)
            }
        }
    }

    private mutating func correctCatalogKey(of id: String, on date: String, by steps: Int, in name: String, read: DateDTO?, over held: Lineup?) {
        guard let old = held?.entries.first(where: { $0.songID == id })?.key else { return }
        // A date left out of the answer for another waiting change has the server's corrected key to come.
        guard hasPending(.lineup(date)) || hasPending(.key(date, id)) || hasPendingSunday(date) && read != nil else { return }
        setKey(KeyNames.corrected(old, by: steps, in: name), of: id, on: date)
    }
}

extension ChangesDTO {
    /// The songs a date in the answer plays in a key, or this person has a key of their own for.
    var songsWithKeys: Set<String> {
        let onDates = sundays.filter { $0.deletedAt == nil }.flatMap { $0.songs.map(\.songID) }
        return Set((onDates + prefs.filter { $0.viewKey != nil }.map(\.songID)).map(\.uuidString))
    }
}
