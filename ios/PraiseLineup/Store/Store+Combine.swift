import Domain
import Foundation

extension Store {
    /// Where `add(_:to:)` saves a new song, which is not always where Add to stands: a group this person does not lead, or has left, takes none.
    /// The exception is the sample church, which no account holds: `add` keeps the song there as the church's own.
    func newSongHome(for target: AddTarget) -> SongHome {
        guard contentState.account?.church != nil, case .group(let id) = target, groupsToAddTo.contains(where: { $0.church.id == id }) else { return .mine }
        return .group(id)
    }

    /// The songs Combine songs offers for a new song saved at `target`: every listed one but those that may not go there.
    func mixScope(for target: AddTarget) -> SongScope {
        let home = newSongHome(for: target)
        return .listed(besides: Set(library.songs(in: .listed(), query: "").rows.lazy.filter { !$0.mayGo(into: home) }.map(\.song.id)))
    }

    /// The song in a slot of Combine songs while it may go into a new song saved at `target`, nil otherwise. The page asks again on every draw and
    /// `saveMix` at Save, because another group can open, or the person's role change, while the page stays open.
    func mixSong(_ id: String, for target: AddTarget) -> Song? {
        library.song(id: id).flatMap { $0.mayGo(into: newSongHome(for: target)) ? $0.song : nil }
    }

    /// The two songs Combine songs opens on: Amazing Grace and It Is Well, the design's default, or listed ones in their place, never one song twice.
    static func mixStart(of songs: [Song]) -> (first: Song, second: Song)? {
        guard let first = songs.first(where: { $0.id == "grace" }) ?? songs.first(where: { $0.id != "well" }),
            let second = songs.first(where: { $0.id == "well" }) ?? songs.first(where: { $0.id != first.id })
        else { return nil }
        return (first, second)
    }

    /// Combine songs' Save: the new song, or nil with nothing saved when one of the two may not go where it would be saved.
    @discardableResult
    func saveMix(name: String, first: String, second: String, picks: [CombinePick], key: String, to target: AddTarget) -> Song? {
        guard let first = mixSong(first, for: target), let second = mixSong(second, for: target) else { return nil }
        let song = Self.combined(name: name, first: first, second: second, picks: picks, key: key)
        return add(song, to: target) ? song : nil
    }
}
