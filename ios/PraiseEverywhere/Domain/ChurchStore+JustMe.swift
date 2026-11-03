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

    /// Just me: this device is the whole app, no sign-in, no network.
    func startJustMe() { mutate { $0.justMe = true } }

    /// Only the launch state calls this until the Plus piece records a real purchase.
    func grantPlus() { mutate { $0.plus = true } }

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
    var stageSongs: [Song] { isJustMe ? setlistSongs : lineup }

    /// "5 songs · about 20 minutes", at four minutes a song.
    static func setlistSummary(count: Int) -> String {
        "\(count) song\(count == 1 ? "" : "s") · about \(count * 4) minutes"
    }
}
