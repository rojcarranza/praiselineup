import Foundation

/// Just me (PRD 6.2 I, screens 25 and 32): a person who plays alone, with no account. Their own songs stay on this device
/// and the first 30 are free.
extension ChurchStore {
    static let freeSongLimit = 30

    /// Chose Just me and has not joined a church since.
    var isJustMe: Bool { state.justMe == true && state.account?.church == nil }

    var hasPlus: Bool { state.plus == true }

    /// Songs this person added for themselves; starter songs and group songs never count.
    var ownSongCount: Int { state.customSongs.filter { $0.own == true }.count }

    var freeSongsLeft: Int { max(0, Self.freeSongLimit - ownSongCount) }

    /// A Just me player on the free tier with all 30 used gets the Plus offer instead of a new song.
    var canAddOwnSong: Bool { !isJustMe || hasPlus || ownSongCount < Self.freeSongLimit }

    /// Songs of this person's own past the free limit need Plus, in a group or not (PRD L: group songs never count).
    var canAddMine: Bool { hasPlus || ownSongCount < Self.freeSongLimit }

    /// Just me: this device is the whole app, no sign-in, no network.
    func startJustMe() { mutate { $0.justMe = true } }

    /// Plus is on: the App Store holds the purchase (or restored it), or a launch argument set it for a picture.
    func grantPlus() { if !hasPlus { mutate { $0.plus = true } } }

    /// Apple took the purchase back. The songs stay on this device; only the 30-song limit and sync come back.
    func revokePlus() { if hasPlus { mutate { $0.plus = nil } } }

    // MARK: Plus sync

    /// The own songs the server should hold. A song saved before sync existed has no time and loses to any real edit.
    func ownSongsForSync() -> [OwnSongDTO] {
        state.customSongs.filter { $0.own == true }.compactMap { song in
            guard let body = try? JSONEncoder().encode(song) else { return nil }
            return OwnSongDTO(id: song.id, body: String(decoding: body, as: UTF8.self), updatedAt: song.changedAt ?? Date(timeIntervalSince1970: 1), deleted: false)
        }
    }

    /// Takes the server's songs that are newer than ours, or that this device has never seen. Plus has no limit, so none is refused.
    func mergeOwnSongs(_ remote: [OwnSongDTO]) {
        mutate { state in
            for item in remote {
                let local = state.customSongs.firstIndex { $0.id == item.id && $0.own == true }
                let localTime = local.flatMap { state.customSongs[$0].changedAt } ?? Date(timeIntervalSince1970: local == nil ? 0 : 1)
                guard item.updatedAt > localTime else { continue }
                if item.deleted { if let local { state.customSongs.remove(at: local) }; continue }
                guard var song = try? JSONDecoder().decode(Song.self, from: Data(item.body.utf8)) else { continue }
                song.own = true
                song.changedAt = item.updatedAt
                if let local { state.customSongs[local] = song } else if !state.customSongs.contains(where: { $0.id == song.id }) { state.customSongs.append(song) }
            }
        }
    }

    // MARK: The setlist

    var setlist: PersonalSetlist { state.setlist ?? PersonalSetlist() }

    var setlistSongs: [Song] { setlist.songIDs.compactMap(song) }

    func saveSetlist(_ setlist: PersonalSetlist) {
        var list = setlist
        let name = list.name.trimmingCharacters(in: .whitespaces)
        list.name = name.isEmpty ? "My setlist" : name
        mutate { $0.setlist = list }
    }

    /// What stage mode plays: a Just me player's setlist, or the church's lineup for this Sunday.
    var stageSongs: [Song] { isJustMe ? setlistSongs : lineupSongs(for: stageDateID ?? thisSunday.id) }
    /// Where each stage song stands in its set; empty when the date has one set.
    var stageSets: [StagePlace] { isJustMe ? [] : stagePlaces(for: stageDateID ?? thisSunday.id) }

    /// "5 songs · about 20 minutes", at four minutes a song.
    static func setlistSummary(count: Int) -> String {
        "\(count) song\(count == 1 ? "" : "s") · about \(count * 4) minutes"
    }
}
