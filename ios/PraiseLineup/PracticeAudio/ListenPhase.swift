import Foundation

/// What happens to the microphone of the tuner: a screen wants it or no longer wants it, the person answers the permission question,
/// the engine fails, and iOS takes the audio for a call and gives it back.
enum ListenEvent: Equatable {
    /// The Tuner page is shown, the app is in front, and the person is on it.
    case want
    /// The page is left, or the app goes to the background.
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
enum ListenPhase: Equatable {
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

    func after(_ event: ListenEvent) -> ListenPhase {
        switch (self, event) {
        case (.off, .want), (.suspended, .want), (.unavailable, .want), (.denied, .want): return .asking
        case (.denied, .unwant): return .denied
        case (_, .unwant): return .off
        case (.asking, .granted): return .listening
        case (.asking, .refused): return .denied
        case (.asking, .failed), (.listening, .failed): return .unavailable
        case (.listening, .systemStopped), (.asking, .systemStopped): return .suspended
        case (.suspended, .systemResumed(shouldResume: true)): return .asking
        case (.suspended, .systemResumed(shouldResume: false)): return .off
        default: return self
        }
    }
}
