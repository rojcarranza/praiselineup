import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case sunday, library, tools, team, settings
    var id: String { rawValue }
    var title: String {
        switch self { case .sunday: "Sunday"; case .library: "Library"; case .tools: "Tools"; case .team: "Team"; case .settings: "Settings" }
    }
    var icon: String {
        switch self { case .sunday: "sun"; case .library: "library-big"; case .tools: "audio-lines"; case .team: "users"; case .settings: "settings" }
    }
    /// The four tabs of the design; Settings sits behind the avatar on iPhone and in the sidebar on iPad.
    static let tabs: [AppSection] = [.sunday, .library, .tools, .team]
}

/// iPhone: four tabs. iPad: sidebar with the same sections plus Settings. Both start where `-peRoute` says (used for screenshots and tests).
struct RootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var section: AppSection = LaunchRoute.current.section
    @State private var settingsPath: [SettingsRoute] = LaunchRoute.current.settingsPath
    @State private var libraryPath: [LibraryRoute] = LaunchRoute.current.libraryPath

    var body: some View {
        Group {
            if sizeClass == .compact {
                PhoneShell(section: $section, settingsPath: $settingsPath, libraryPath: $libraryPath)
            } else {
                PadShell(section: $section, settingsPath: $settingsPath, libraryPath: $libraryPath)
            }
        }
        .background(PEColor.bgApp)
    }
}

/// Launch argument `-peRoute sunday|library|tools|team|settings|gallery|gallery-<group>|song-<id>|combine|import`.
struct LaunchRoute {
    /// The review of the files `-peImport` named, read by the app at launch before the route is built.
    nonisolated(unsafe) static var importReview: ImportReview?

    var section: AppSection = .sunday
    var settingsPath: [SettingsRoute] = []
    var libraryPath: [LibraryRoute] = []

    var songID: String? { if case .song(let id)? = libraryPath.first { id } else { nil } }

    static let current: LaunchRoute = {
        guard let raw = UserDefaults.standard.string(forKey: "peRoute") else { return LaunchRoute() }
        if raw == "gallery" { return LaunchRoute(section: .settings, settingsPath: [.gallery]) }
        if raw.hasPrefix("gallery-"), let g = GalleryGroup(rawValue: String(raw.dropFirst(8))) {
            return LaunchRoute(section: .settings, settingsPath: [.gallery, .group(g)])
        }
        if raw.hasPrefix("song-") { return LaunchRoute(section: .library, libraryPath: [.song(String(raw.dropFirst(5)))]) }
        if raw == "combine" { return LaunchRoute(section: .library, libraryPath: [.combine]) }
        if raw == "import", let review = importReview { return LaunchRoute(section: .library, libraryPath: [.importReview(review)]) }
        return LaunchRoute(section: AppSection(rawValue: raw) ?? .sunday)
    }()
}
