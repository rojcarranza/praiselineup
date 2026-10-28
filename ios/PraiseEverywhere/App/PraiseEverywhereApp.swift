import SwiftUI
import UIKit

@main
struct PraiseEverywhereApp: App {
    @State private var settings = DisplaySettings()

    init() { PENavigationAppearance.apply() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .preferredColorScheme(settings.appearance.colorScheme)
                .tint(PEColor.accent)
        }
    }
}

/// Large titles in Newsreader, inline titles in Figtree, on the linen background.
enum PENavigationAppearance {
    static func apply() {
        let large = UIFont(name: "Newsreader-Medium", size: PEText.displayL.token.size)
        let inline = UIFont(name: "Figtree-SemiBold", size: PEText.headline.token.size)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        if let large { appearance.largeTitleTextAttributes = [.font: large, .foregroundColor: PEColor.uiColor("text-primary")] }
        if let inline { appearance.titleTextAttributes = [.font: inline, .foregroundColor: PEColor.uiColor("text-primary")] }
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}
