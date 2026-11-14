import Foundation

/// Who started the click that is running. Each screen follows and stops only its own click.
enum ClickOwner: Equatable, Hashable {
    /// The Tools tab's metronome.
    case tools
    /// The song page's click, for the song the page shows.
    case song(String)
    /// Stage mode's click, for the song the stage shows.
    case stage(String)
}

/// What a running click is: its owner. The tempo, time signature and sound stay with `MetronomeEngine`, so a later
/// reader of the beats (a backing band, following the leader) reads one run through `ClickState`.
struct ClickRun: Equatable {
    var owner: ClickOwner
}

/// What happens to the click, as a screen sees it.
enum ClickEvent: Equatable {
    case start(ClickOwner)
    /// A screen's own stop button: it stops only its own click.
    case stop(ClickOwner)
    /// A screen goes away: it stops only its own click, so a click from elsewhere carries on.
    case ownerLeft(ClickOwner)
    /// The song page moved to another song, or stage mode did: the click of the song or stage follows it.
    case songChanged(String)
    /// The click stops whoever owns it (the tuner opens, the audio session is taken).
    case stopAll
}

/// The click is stopped or running, and a running click names its owner. `after(_:)` is the one function every move goes through.
enum ClickState: Equatable {
    case stopped
    case running(ClickRun)

    var owner: ClickOwner? {
        if case .running(let run) = self { return run.owner }
        return nil
    }

    func isRunning(for owner: ClickOwner) -> Bool { self.owner == owner }

    func after(_ event: ClickEvent) -> ClickState {
        switch event {
        case .start(let owner):
            return .running(ClickRun(owner: owner))
        case .stop(let owner), .ownerLeft(let owner):
            return self.owner == owner ? .stopped : self
        case .songChanged(let id):
            switch owner {
            case .song?: return .running(ClickRun(owner: .song(id)))
            case .stage?: return .running(ClickRun(owner: .stage(id)))
            case .tools?, nil: return self
            }
        case .stopAll:
            return .stopped
        }
    }
}
