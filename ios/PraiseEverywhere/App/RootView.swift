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

    var body: some View {
        Group {
            if sizeClass == .compact {
                PhoneShell(section: $section, settingsPath: $settingsPath)
            } else {
                PadShell(section: $section, settingsPath: $settingsPath)
            }
        }
        .background(PEColor.bgApp)
    }
}

/// Launch argument `-peRoute sunday|library|tools|team|settings|gallery|gallery-<group>`.
struct LaunchRoute {
    var section: AppSection = .sunday
    var settingsPath: [SettingsRoute] = []

    static var current: LaunchRoute {
        guard let raw = UserDefaults.standard.string(forKey: "peRoute") else { return LaunchRoute() }
        if raw == "gallery" { return LaunchRoute(section: .settings, settingsPath: [.gallery]) }
        if raw.hasPrefix("gallery-"), let g = GalleryGroup(rawValue: String(raw.dropFirst(8))) {
            return LaunchRoute(section: .settings, settingsPath: [.gallery, .group(g)])
        }
        return LaunchRoute(section: AppSection(rawValue: raw) ?? .sunday)
    }
}
