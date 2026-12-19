import Foundation

/// The feature switch for payment (PLS-320). PraiseLineup is free for now: no purchase, no 30-song limit, no Plus screens,
/// and no App Store check at launch. A later release turns payment on by changing `releaseEnabled` to true; that is a build-time
/// switch, never a server one (App Store guideline 2.5.19 forbids switching purchases on from a server).
/// Debug builds can also turn it on for one run with the launch argument `-plPayments`, which keeps `PlusTests` and
/// `PlusUITests` running against the purchase code.
enum Payments {
    /// Release builds: set to true in the release that starts charging.
    static let releaseEnabled = false

    #if DEBUG
        /// Tests set this to run the purchase code; a Debug launch sets it with `-plPayments`.
        nonisolated(unsafe) static var enabled = CommandLine.arguments.contains("-plPayments")
    #else
        static var enabled: Bool { releaseEnabled }
    #endif
}
