import SwiftUI

/// A page over the first one of a stack: the first tab's or Settings', which the iPhone pushes over it. One type for every such stack, so
/// its path is a list the app can read; a path of mixed types can only be counted.
enum PageRoute: Hashable {
    case lineup(DateRoute)
    case settings(SettingsRoute)

    var lineup: DateRoute? { if case .lineup(let route) = self { route } else { nil } }
    var settings: SettingsRoute? { if case .settings(let route) = self { route } else { nil } }
}

private struct OpenLineupPageKey: EnvironmentKey { static let defaultValue: (@MainActor @Sendable (DateRoute) -> Void)? = nil }

extension EnvironmentValues {
    /// Opens the next page of the first tab in the stack or the column this page stands in. nil where a page pushes its own, as those of
    /// the Groups tab's Schedule do.
    var openLineupPage: (@MainActor @Sendable (DateRoute) -> Void)? {
        get { self[OpenLineupPageKey.self] }
        set { self[OpenLineupPageKey.self] = newValue }
    }
}
