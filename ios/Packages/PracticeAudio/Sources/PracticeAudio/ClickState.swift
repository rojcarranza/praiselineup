import Foundation

/// Who started the click that is running. Each screen follows and stops only its own click.
public enum ClickOwner: Equatable, Hashable, Sendable {
    /// The Tools tab's metronome.
    case tools
    /// The song page's click. It carries no song: one page is live at a time, and it comes and goes with the page.
    case song
    /// Stage mode's click. It carries no song: the stage's list of songs changes under it (a sync), and stage mode owns its click whichever song it shows.
    case stage
}

/// What a running click is: its owner. The tempo, time signature and sound stay with `MetronomeEngine`, so a later
/// reader of the beats (a backing band, following the leader) reads one run through `ClickState`.
public struct ClickRun: Equatable, Sendable {
    public var owner: ClickOwner
}

/// What happens to the click, as a screen sees it.
public enum ClickEvent: Equatable, Sendable {
    case start(ClickOwner)
    /// A screen goes away: it stops only its own click, so a click from elsewhere carries on.
    case ownerLeft(ClickOwner)
    /// The click stops whoever owns it (the person stops it, the tuner opens, stage mode opens over another screen's click).
    case stopAll
}

/// The click is stopped or running, and a running click names its owner. `after(_:)` is the one function every start and every owner's stop goes through; the engine asks it whether a stop from a screen reaches the running click.
public enum ClickState: Equatable, Sendable {
    case stopped
    case running(ClickRun)

    public var owner: ClickOwner? {
        if case .running(let run) = self { return run.owner }
        return nil
    }

    public func isRunning(for owner: ClickOwner) -> Bool { self.owner == owner }

    public func after(_ event: ClickEvent) -> ClickState {
        switch event {
        case .start(let owner):
            return .running(ClickRun(owner: owner))
        case .ownerLeft(let owner):
            return self.owner == owner ? .stopped : self
        case .stopAll:
            return .stopped
        }
    }
}
