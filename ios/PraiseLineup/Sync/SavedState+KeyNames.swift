import ChordKit
import Domain
import Foundation

/// How far the server's copy of a song moves the name of its key, in half steps.
struct KeyNameMove: Equatable {
    /// This phone's name for it, and so every key held here that counts from it.
    var here = 0
    /// The server's name, since this phone last read it. A date the server has not changed since still counts from the name before.
    var server = 0
    /// How far this phone's name was from the server's before (`SyncState.keyNameShifts`), and how far it is now.
    var before = 0
    var after = 0
}

/// A corrected key name (`KeyCorrection`) on the planned dates and on a person's own key, which count from it: they take the corrected name too
/// and keep their chords (PRD 6.1 D). The server keeps the song's name and each date's key apart and hears them in separate saves, so this phone
/// sends a date's key as the server names it until the song's save is answered, and the key by its new name right after. A leader's phone that
/// reads a correction does the same for the dates the server has not changed since, which corrects them after a save from an older app too.
/// proofs/tla/KeyNameCorrection.tla states the orders this holds in.
extension SavedState {
    /// A key held here as the server names it now.
    func serverKey(_ key: String, of songID: String) -> String {
        let shift = keyNameShift(of: songID)
        return shift == 0 ? key : KeyNames.corrected(key, by: -shift, in: key)
    }

    /// A key from the server as this phone names it now.
    func heldKey(_ key: String, of songID: String) -> String {
        let shift = keyNameShift(of: songID)
        guard shift != 0, let song = song(songID) else { return key }
        return KeyNames.corrected(key, by: shift, in: song.key)
    }

    private func keyNameShift(of songID: String) -> Int { sync?.keyNameShifts[songID] ?? 0 }

    private mutating func setKeyNameShift(_ shift: Int, of songID: String) {
        guard keyNameShift(of: songID) != shift else { return }
        sync?.keyNameShifts[songID] = shift == 0 ? nil : shift
    }

    /// A song is about to be saved here. A corrected name goes to every held date and to this person's own key; the server hears of the dates
    /// only once it has the song (`takeKeyName`).
    mutating func correctKeyName(from old: Song, to new: Song) {
        guard let steps = KeyCorrection.steps(from: old, to: new), steps != 0 else { return }
        for date in (lineups ?? [:]).keys { moveKeys(of: new.id, on: date, by: steps, in: new.key) }
        // A starter song's settings are the person's in every group, where the song keeps its name.
        if new.own == true || !SampleGroup.bundled.contains(where: { $0.id == new.id }) { moveOwnKey(of: new.id, by: steps, in: new.key) }
        if sync?.songVersions[new.id] != nil { setKeyNameShift(inOctave(keyNameShift(of: new.id) + steps), of: new.id) }
    }

    /// Reads the name in the server's copy of a song, right before the library takes that copy or, while a change of the song waits here, keeps
    /// its own. `ownSave` says the copy is a save of this phone's.
    mutating func readKeyName(of theirs: Song, over mine: Song?, waits: Bool = false, ownSave: Bool = false) -> KeyNameMove {
        guard let mine else { return KeyNameMove() }
        var move = KeyNameMove(before: keyNameShift(of: theirs.id))
        if waits {
            // With the chords moved here since, the two names no longer say how far apart they are: what was known before stands.
            move.after = KeyCorrection.steps(from: theirs, to: mine) ?? (ownSave ? 0 : move.before)
            move.server = inOctave(move.before - move.after)
        } else {
            // Their other key with its chords leaves the dates as they were planned, less a correction of this phone's that ends here.
            move.here = KeyCorrection.steps(from: mine, to: theirs) ?? inOctave(-move.before)
            move.server = inOctave(move.before + move.here)
        }
        setKeyNameShift(move.after, of: theirs.id)
        return move
    }

    /// Reads the names in the whole group's songs, right before they replace the ones held here. Answers what moved, by song id.
    mutating func readKeyNames(of songs: [SongDTO]) -> [String: KeyNameMove] {
        var moves: [String: KeyNameMove] = [:]
        for dto in songs where !dto.starter && dto.deletedAt == nil {
            let id = dto.id.uuidString
            let mine = customSong(id)
            moves[id] = readKeyName(of: song(from: dto, keeping: mine), over: mine, waits: hasPending(.song(id)) || hasPending(.removeSong(id)))
        }
        return moves.filter { $0.value.here != 0 || $0.value.server != 0 }
    }

    /// Whether a teammate's newer copy of a song names its key other than this phone knew, or ends a correction made here.
    func movesKeyName(_ theirs: SongDTO) -> Bool {
        let id = theirs.id.uuidString
        guard let mine = song(id) else { return false }
        return keyNameShift(of: id) != 0 || KeyCorrection.steps(from: mine, to: song(from: theirs)) ?? 0 != 0
    }

    /// Whether the next change to go counts from what the server holds by then: a song whose corrected name it does not have, or a person's
    /// chords that only a changed chart moved, which go after those another device of theirs saved since.
    var readsBeforeNext: Bool {
        switch sync?.outbox.waiting.first {
        case .song(let id), .removeSong(let id): keyNameShift(of: id) != 0
        case .prefs(let id): prefs[id]?.holdsFound == true
        default: false
        }
    }

    /// The server answered a save of this phone's with a copy of the song. Every held date the server still names by the old name is sent again.
    mutating func takeKeyName(_ move: KeyNameMove, of songID: String) {
        guard move.here != 0 || move.server != 0, let key = song(songID)?.key else { return }
        for date in datesPlaying(songID) {
            moveKeys(of: songID, on: date, by: move.here, in: key)
            if move.server != 0 { sendKey(of: songID, on: date) }
        }
        moveOwnKey(of: songID, by: move.here, in: key)
        if move.server != 0 { sendOwnKey(of: songID) }
    }

    /// Takes the names a pull brought (`moves`, by song id) to the keys held here, after the answer's own dates and settings are in place.
    /// `lineups` and `prefs` are this phone's from before the answer.
    mutating func takeKeyNames(
        _ moves: [String: KeyNameMove], in answer: ChangesDTO, over lineups: [String: Lineup], and prefs: [String: SongPrefs]
    ) {
        let answered = Dictionary(answer.sundays.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { $1 })
        let leads = account?.church?.role.isLeader == true
        for (id, move) in moves where move.here != 0 || move.server != 0 {
            guard let song = song(id) else { continue }
            for date in datesPlaying(id) {
                let old = lineups[date]?.entries.first { $0.songID == id }?.key
                let waits = hasPending(.lineup(date)) || hasPending(.key(date, id))
                if !waits, let key = answered[date]?.songs.first(where: { $0.songID.uuidString == id })?.key,
                    // The key this phone sent under the name before comes back in the answer that brings the new name.
                    !(move.server != 0 && sync?.keysSentUnread.contains(date) == true && isSame(key, as: old, before: move))
                {
                    setKey(heldKey(key, of: id), of: id, on: date)
                } else if waits || move.server == 0 || leads {
                    setKey(old.map { KeyNames.corrected($0, by: move.here, in: song.key) }, of: id, on: date)
                    if !waits, move.server != 0 { sendKey(of: id, on: date) }
                }
            }
            // No one else sends a person's own key, so one in the answer is news only where it is not the one held here.
            guard let old = prefs[id]?.key else { continue }
            let read = answer.prefs.first { $0.songID.uuidString == id }
            let isNews = read != nil && !(move.server != 0 && read?.viewKey.map { isSame($0, as: old, before: move) } == true)
            guard hasPendingPrefs(id) || !isNews else { continue }
            self.prefs[id]?.key = KeyNames.corrected(old, by: move.here, in: song.key)
            // With another setting waiting, news is left to the pull after its save: sent now, the key held here would go over it.
            if move.server != 0, !isNews { sendOwnKey(of: id) }
        }
        for date in sync?.keysSentUnread ?? [] where answered[date] != nil && !queue.contains(where: { $0.sendsKey(on: date) }) {
            sync?.keysSentUnread.remove(date)
        }
    }

    /// Takes the names in the whole group's answer (`readKeyNames`) once its songs are in place. A whole answer lists every date, so one the server
    /// has not changed since this phone last asked for changes is told by its time: it still counts from the name before.
    mutating func takeKeyNames(_ moves: [String: KeyNameMove], inWhole answer: ChangesDTO) {
        var changed = answer
        if let since = sync?.since { changed.sundays.removeAll { $0.updatedAt.map { $0 < since } ?? false } }
        let heldPrefs = prefs
        for dto in answer.prefs where moves[dto.songID.uuidString] != nil && !hasPendingPrefs(dto.songID.uuidString) { applyPref(dto) }
        takeKeyNames(moves, in: changed, over: lineups ?? [:], and: heldPrefs)
    }

    /// A key sent again went under the name it had, which this phone may have read a correction of since. Where the server holds the key `sent`,
    /// it does not have the corrected one, so that goes next. Another key there is a teammate's, who had the name.
    mutating func followKeyName(of songID: String, on date: String, sent: String, held: String) {
        // The server itself corrects a catalog song's key (`SavedState+CatalogKeys`).
        guard catalogVersion(of: songID) == nil, let now = lineups?[date]?.entries.first(where: { $0.songID == songID })?.key else { return }
        guard KeyNames.index(of: held) == KeyNames.index(of: sent), KeyNames.index(of: serverKey(now, of: songID)) != KeyNames.index(of: sent) else { return }
        sendKey(of: songID, on: date)
    }

    /// Whether the server's key is the one held here from before the move.
    private func isSame(_ key: String, as held: String?, before move: KeyNameMove) -> Bool {
        held.map { inOctave(KeyNames.index(of: $0) - move.before) } == KeyNames.index(of: key)
    }

    // MARK: The keys held here

    /// The held dates that play the song: the coming ones in order, then the passed ones from the last back, as their keys go to the server.
    private func datesPlaying(_ songID: String) -> [String] {
        let now = PLClock.now
        let dates = (services ?? []).filter { lineups?[$0.id]?.contains(songID) == true }
        return (dates.filter { $0.date >= now } + dates.filter { $0.date < now }.reversed()).map(\.id)
    }

    private mutating func moveKeys(of songID: String, on date: String, by steps: Int, in songKey: String) {
        guard steps != 0, var lineup = lineups?[date], lineup.contains(songID) else { return }
        for i in lineup.entries.indices where lineup.entries[i].songID == songID {
            lineup.entries[i].key = lineup.entries[i].key.map { KeyNames.corrected($0, by: steps, in: songKey) }
        }
        lineups?[date] = lineup
    }

    mutating func setKey(_ key: String?, of songID: String, on date: String) {
        guard var lineup = lineups?[date] else { return }
        for i in lineup.entries.indices where lineup.entries[i].songID == songID { lineup.entries[i].key = key }
        lineups?[date] = lineup
    }

    private mutating func moveOwnKey(of songID: String, by steps: Int, in songKey: String) {
        guard steps != 0, let key = prefs[songID]?.key else { return }
        prefs[songID]?.key = KeyNames.corrected(key, by: steps, in: songKey)
    }

    private mutating func sendKey(of songID: String, on date: String) { sync?.move(.enqueue(.key(date, songID))) }

    private mutating func sendOwnKey(of songID: String) {
        guard prefs[songID]?.key != nil else { return }
        prefs[songID]?.changed(.key)
        sync?.move(.enqueue(.prefs(songID)))
    }

    private func inOctave(_ steps: Int) -> Int { ((steps % 12) + 12) % 12 }
}

extension OutboxOp {
    /// Whether the change carries the key of a song on this date.
    fileprivate func sendsKey(on date: String) -> Bool {
        switch self {
        case .lineup(date), .key(date, _): true
        default: false
        }
    }
}
