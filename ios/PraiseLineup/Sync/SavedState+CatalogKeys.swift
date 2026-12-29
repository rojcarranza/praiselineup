import ChordKit
import Domain
import Foundation

/// A corrected key name (`KeyCorrection`) on a song of the licensed catalog. The server moves every key that counts from the name in the save
/// that corrects it: the dates' and people's own. A key that waits here, or that crossed the correction on its way, still counts from the name
/// this phone read, and the server cannot tell it from one a leader chose, so the phone corrects it (PRD 6.1 D).
///
/// That holds only while every key held here counts from the held copy's name. `/changes` carries the keys and `catalog-songs` the names, so
/// `SyncEngine.pull` takes the two together and never one alone. proofs/tla/CatalogKeyName.tla states the orders this holds in.
extension SavedState {
    private func catalogSong(_ id: String) -> Song? { sync?.catalog.first { $0.id == id } }

    /// The key name of each catalog song held here.
    var catalogKeyNames: [String: String] { Dictionary((sync?.catalog ?? []).map { ($0.id, $0.key) }, uniquingKeysWith: { $1 }) }

    /// Whether the next change to go carries a key that counts from a catalog song's name.
    var sendsCatalogKeyNext: Bool {
        switch sync?.outbox.waiting.first {
        case .lineup(let date): lineups?[date]?.entries.contains { catalogSong($0.songID) != nil } == true
        case .key(_, let id): catalogSong(id) != nil
        case .prefs(let id): catalogSong(id) != nil && prefs[id]?.key != nil
        default: false
        }
    }

    /// Whether an answer holds a catalog song's key that this phone does not hold, or sent and has not read back: it may count from a name
    /// this phone has not read.
    func bringsCatalogKeys(_ c: ChangesDTO) -> Bool {
        bringsCatalogKeys(in: c.sundays)
            || c.prefs.contains { pref in
                let song = pref.songID.uuidString
                guard catalogSong(song) != nil else { return false }
                return sync?.keysSentUnread.contains(song) == true || prefs[song]?.key.map(KeyNames.normalized) != pref.viewKey.map(KeyNames.normalized)
            }
    }

    func bringsCatalogKeys(in dates: [DateDTO]) -> Bool {
        dates.contains { date in
            let id = date.id.uuidString
            guard date.deletedAt == nil else { return false }
            return date.songs.contains { row in
                let song = row.songID.uuidString
                guard catalogSong(song) != nil else { return false }
                let held = lineups?[id]?.entries.first { $0.songID == song }?.key
                return sync?.keysSentUnread.contains(id) == true || held != KeyNames.normalized(row.key)
            }
        }
    }

    /// Whether the catalog names a song's key other than `names` does. A song `names` lacks has no key here that counts from another name.
    static func movesCatalogName(_ catalog: [SongDTO], from names: [String: String]) -> Bool {
        catalog.contains { song in names[song.id.uuidString].map { $0 != KeyNames.normalized(song.key) } ?? false }
    }

    /// Puts the names the server sent on the copies held here and corrects the keys it could not, after the rest of the answer is in place.
    /// `lineups` and `prefs` are this phone's from before the answer. Which songs are offered changes only on a full refresh (`applyCatalog`,
    /// proofs/Rules/R32.lean), so a copy keeps its licence and whether it is listed.
    mutating func takeCatalogNames(
        _ songs: [SongDTO], in answer: ChangesDTO, over lineups: [String: Lineup], and prefs: [String: SongPrefs]
    ) {
        let dates = Dictionary(answer.sundays.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { $1 })
        for dto in songs {
            let id = dto.id.uuidString
            let theirs = song(from: dto)
            let elsewhere = visibleParked.values.compactMap { $0.rows.sync?.catalog.first { $0.id == id } }
            let index = sync?.catalog.firstIndex { $0.id == id }
            let mine = index.flatMap { sync?.catalog[$0] }
            if let index, let mine {
                sync?.catalog[index].key = theirs.key
                sync?.catalog[index].chordPro = theirs.chordPro
                if let steps = KeyCorrection.steps(from: mine, to: theirs), steps != 0 {
                    for date in lineups.keys { correctCatalogKey(of: id, on: date, by: steps, in: theirs.key, read: dates[date], over: lineups[date]) }
                }
            }
            // A person's own key is one for all their groups, and each group reads the catalog for itself: the first to read the name moves it.
            if !elsewhere.contains(where: { $0.key == theirs.key }), let before = mine ?? elsewhere.first,
                let steps = KeyCorrection.steps(from: before, to: theirs), steps != 0
            {
                correctOwnCatalogKey(of: id, by: steps, in: theirs.key, read: answer.prefs.first { $0.songID == dto.id }, over: prefs[id])
            }
            if answer.prefs.contains(where: { $0.songID == dto.id }), !hasPendingPrefs(id) { sync?.keysSentUnread.remove(id) }
        }
    }

    private mutating func correctCatalogKey(of id: String, on date: String, by steps: Int, in name: String, read: DateDTO?, over held: Lineup?) {
        guard let old = held?.entries.first(where: { $0.songID == id })?.key else { return }
        let waits = hasPending(.lineup(date)) || hasPending(.key(date, id))
        // The server would have moved a key it had before the correction, so one that comes back as it was sent reached it after.
        let crossed =
            sync?.keysSentUnread.contains(date) == true
            && read?.songs.first { $0.songID.uuidString == id }.map { KeyNames.normalized($0.key) } == KeyNames.normalized(old)
        // A date left out of the answer for another waiting change has the server's corrected key to come.
        guard waits || crossed || hasPendingSunday(date) && read != nil else { return }
        setKey(KeyNames.corrected(old, by: steps, in: name), of: id, on: date)
        if crossed, !waits { sync?.move(.enqueue(.key(date, id))) }
    }

    private mutating func correctOwnCatalogKey(of id: String, by steps: Int, in name: String, read: PrefDTO?, over held: SongPrefs?) {
        guard let old = held?.key else { return }
        let waits = hasPendingPrefs(id)
        let crossed = sync?.keysSentUnread.contains(id) == true && read?.viewKey.map(KeyNames.normalized) == KeyNames.normalized(old)
        guard waits || crossed else { return }
        prefs[id]?.key = KeyNames.corrected(old, by: steps, in: name)
        if crossed, !waits { sync?.move(.enqueue(.prefs(id))) }
    }
}
