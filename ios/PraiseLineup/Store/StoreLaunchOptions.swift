import Domain
import Foundation

/// What a test launch changes about `Store`, set by `AppDependencies` at start-up and empty for the app a person holds, so no
/// store file reads launch arguments.
struct StoreLaunchOptions: Sendable {
    /// `-showStarterSongs 1|0`: the Starter songs switch for a run; the server's answer does not change it.
    var forcedStarterSongs: Bool?
    /// `team=<n>`: the sample band has that many people.
    var teamSize: Int?
    /// `guide=1`: the sample group shows its getting-started card.
    var showsGuide = false
    /// `away=...`: the sample church's people marked away, by name.
    var sampleAway: [String: [AwayRange]] = [:]
}
