import Foundation

/// The defaults the tuner's and metronome's kept choices live in. The app sets it once, at launch before anything here reads it, to its
/// data root's suite (`DataRoot.defaults`), so a UI test's launch starts on the guitar and the click without a list of keys to forget.
public enum PracticeDefaults {
    public nonisolated(unsafe) static var current: UserDefaults = .standard
}
