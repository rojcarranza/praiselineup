/// How the last sync round ended, kept apart from whether a round is running now, so a round never hides the Update the app banner or
/// the Offline line while it runs. `after(_:)` is the one function that moves it; `SyncEngine` moves it only through that,
/// and everything else can only read it.
struct SyncStatus: Equatable {
    /// `updateRequired` carries the oldest app version the server still serves, when it named one.
    enum Outcome: Equatable {
        case idle, offline
        case updateRequired(String?)
        case failed(String)
    }
    enum Event: Equatable {
        case roundStarted
        case roundEnded(Outcome)
    }

    /// How the last round ended; idle before the first round ends.
    private(set) var outcome: Outcome = .idle
    private(set) var isRunning = false
    /// How many rounds have ended since launch, whatever their outcome.
    private(set) var rounds = 0

    mutating func after(_ event: Event) {
        switch event {
        case .roundStarted: isRunning = true
        case .roundEnded(let ended):
            outcome = ended
            isRunning = false
            rounds += 1
        }
    }
}
