import Domain
import Foundation

/// The share panel's one state (PLS-649): reading the page, the song ready to save, a page that gave no song, or saved. `handle(_:)` makes every
/// move and says what the panel must do outside (write the file, remember the pick, close); nothing else writes `state`.
struct ShareImport: Equatable {
    enum Problem: Equatable, Error {
        /// The page has no block of chords, and nothing was selected that has any.
        case noChords
        /// The link Chrome shared could not be loaded: the page needs a connection.
        case needsConnection
    }

    struct Ready: Equatable {
        var song: Song
        /// The libraries that already hold this song (the import review's rule: the same id or CCLI number). Saving there would write over its chart.
        var heldIn: Set<ShareTarget>
    }

    enum State: Equatable {
        case reading
        case ready(Ready)
        case unreadable(Problem)
        case saved
    }

    enum Event {
        case read(Song, heldIn: Set<ShareTarget>)
        case failed(Problem)
        case pick(ShareTarget)
        case save
        case cancel
    }

    enum Effect: Equatable {
        case hand(SharedSongFile)
        case remember(ShareTarget)
        case close
    }

    /// Whether the library picked already holds the song.
    var alreadyHeld: Bool {
        if case .ready(let ready) = state { return ready.heldIn.contains(target) }
        return false
    }

    private(set) var state = State.reading
    /// The Add to pick, ticked from the start.
    private(set) var target: ShareTarget

    init(target: ShareTarget = .mine) { self.target = target }

    @discardableResult
    mutating func handle(_ event: Event, now: Date = .now) -> [Effect] {
        switch (state, event) {
        case (.reading, .read(let song, let held)):
            state = .ready(Ready(song: song, heldIn: held))
        case (.reading, .failed(let problem)):
            state = .unreadable(problem)
        case (.ready, .pick(let pick)):
            target = pick
        case (.ready(let ready), .save) where !ready.heldIn.contains(target):
            state = .saved
            return [.hand(SharedSongFile(song: ready.song, target: target, savedAt: now)), .remember(target), .close]
        case (_, .cancel):
            return [.close]
        default:
            break
        }
        return []
    }
}
