import Domain
import Foundation

extension Store {
    /// The song in a slot of Combine songs while it may go into a new song saved at `target`, nil otherwise. The page asks again on every draw and
    /// `saveMix` at Save, because another group can open, or the person's role change, while the page stays open.
    func mixSong(_ id: String, for target: AddTarget) -> Song? {
        library.song(id: id).flatMap { $0.mayGo(into: newSongHome(for: target)) ? $0.song : nil }
    }

    /// Combine songs' Save: the new song, or nil with nothing saved when one of the two may not go where it would be saved.
    @discardableResult
    func saveMix(name: String, first: String, second: String, picks: [CombinePick], key: String, to target: AddTarget) -> Song? {
        guard let first = mixSong(first, for: target), let second = mixSong(second, for: target) else { return nil }
        let song = Self.combined(name: name, first: first, second: second, picks: picks, key: key)
        return add(song, to: target) ? song : nil
    }
}
