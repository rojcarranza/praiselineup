import Foundation

/// What happens to one sound: its engine starts, iOS stops it (a call, Siri, an alarm) and may offer it back, or the person stops it.
public enum AudioRunEvent: Equatable, Sendable {
    /// The person starts it, or starts it again.
    case start
    /// The engine is going and sounds.
    case started
    /// The engine could not start.
    case startFailed
    /// The person (or the app) stops it.
    case stop
    /// iOS took the audio: an interruption began.
    case systemStopped
    /// The interruption ended; `shouldResume` is iOS's own word on whether the sound may carry on by itself.
    case systemResumed(shouldResume: Bool)
}

/// Where one sound stands: the click and the pad each hold one (the tuner's microphone is a `ListenPhase`).
/// `after(_:)` is the one function every move goes through, so every sound follows one rule when iOS stops and gives back the audio.
/// `PlaybackSession` observes the interruption once and sends each holder `systemStopped` and `systemResumed`.
///
/// A sound the system stopped is `suspended`: it shows as stopped, keeps where it was, and carries on by itself only when iOS says it may
/// (the captain's answer `resume: carry-on`); otherwise it stays stopped until tapped.
public enum AudioRun: Equatable, Sendable {
    case stopped
    /// The engine is being started, after a tap or after an interruption that iOS ended with an offer to resume.
    case starting
    case running
    /// iOS stopped it; it is not sounding.
    case suspended
    /// The engine could not start.
    case failed

    /// True only while it sounds. A suspended sound reads as stopped.
    public var isSounding: Bool { self == .running }

    public func after(_ event: AudioRunEvent) -> AudioRun {
        switch (self, event) {
        case (_, .start): return .starting
        case (.starting, .started): return .running
        case (.starting, .startFailed), (.running, .startFailed): return .failed
        case (_, .stop): return .stopped
        case (.running, .systemStopped), (.starting, .systemStopped): return .suspended
        case (.suspended, .systemResumed(shouldResume: true)): return .starting
        case (.suspended, .systemResumed(shouldResume: false)): return .stopped
        default: return self
        }
    }
}
