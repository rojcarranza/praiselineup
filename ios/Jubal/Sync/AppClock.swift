import Foundation

/// The time source for code that waits or measures how long it has been (the sync loop's pause between rounds, its short pause before
/// sending an edit, its five-minute full refresh). Production uses `SystemClock`; a test hands in a clock it moves itself, so the test
/// never waits on a busy Mac's real time.
protocol AppClock: Sendable {
    /// A steady reading that only grows; only differences between two readings mean anything.
    var now: Duration { get }
    /// Returns after `duration` of this clock's time, or throws `CancellationError` when the task is cancelled first.
    func sleep(for duration: Duration) async throws
}

/// The device's own steady clock, which keeps counting while the app sleeps in the background.
struct SystemClock: AppClock {
    private let origin = ContinuousClock.now
    var now: Duration { origin.duration(to: .now) }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
}
