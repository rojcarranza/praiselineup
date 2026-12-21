import Foundation

/// What happens to the microphone of the tuner: a screen wants it or no longer wants it, the person answers the permission question,
/// the engine fails, and iOS takes the audio for a call and gives it back.
public enum ListenEvent: Equatable, Sendable {
    /// The Tuner page is shown.
    case want
    /// The page is left.
    case unwant
    case granted
    case refused
    /// The microphone could not start: no input, or the engine failed.
    case failed
    case systemStopped
    case systemResumed(shouldResume: Bool)
}

/// When the tuner's microphone is open, as one value. `after(_:)` is the one function every move goes through: a stop during the permission
/// question is not lost (an unwanted `asking` ends `off`), and a listen iOS stopped (`suspended`) listens again when iOS says it may.
public enum ListenPhase: Equatable, Sendable {
    case off
    /// Waiting for the answer to the microphone question, or for the engine to start.
    case asking
    case listening
    /// iOS stopped the microphone for a call.
    case suspended
    /// The person said no to the microphone.
    case denied
    /// No input on this device.
    case unavailable

    public func after(_ event: ListenEvent) -> ListenPhase {
        switch (self, event) {
        case (.off, .want), (.suspended, .want), (.unavailable, .want), (.denied, .want): return .asking
        case (.denied, .unwant): return .denied
        case (_, .unwant): return .off
        case (.asking, .granted): return .listening
        case (.asking, .refused): return .denied
        case (.asking, .failed), (.listening, .failed): return .unavailable
        case (.listening, .systemStopped), (.asking, .systemStopped): return .suspended
        // The page is still shown (leaving it ends `suspended` through `unwant`), so the tuner listens again whatever iOS offers: it has no Play button.
        case (.suspended, .systemResumed): return .asking
        default: return self
        }
    }
}
