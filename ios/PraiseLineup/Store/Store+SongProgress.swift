import Domain
import Foundation

extension Store {
    /// The mark a song row shows: the person's own.
    func shownProgress(_ id: String) -> PLProgressLabel? { prefs(id).progress?.label }

    /// Sets, or with nil clears, the person's mark on a song; it goes to their other devices with their other song settings. Any offer ends.
    func setProgress(_ mark: SongProgress?, for id: String) {
        update(id) {
            $0.progress = mark
            $0.canPlayOffer = nil
        }
    }
}
