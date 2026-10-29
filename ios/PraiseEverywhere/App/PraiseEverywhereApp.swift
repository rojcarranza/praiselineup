import SwiftUI
import UIKit

@main
struct PraiseEverywhereApp: App {
    @State private var settings = DisplaySettings()
    @State private var store: ChurchStore

    init() {
        PENavigationAppearance.apply()
        let settings = DisplaySettings()
        let store = ChurchStore(reset: LaunchState.resetsStore)
        let imports = LaunchState.importURLs
        if !imports.isEmpty {
            let review = SongImport.review(SongImport.read(imports), existing: store.songs)
            if LaunchState.importSaves { review.newSongs.forEach(store.add) } else { LaunchRoute.importReview = review }
        }
        LaunchState.current.applyChurch(to: store, settings: settings)
        if let songID = LaunchRoute.current.songID { LaunchState.current.apply(to: store, settings: settings, songID: songID) }
        _settings = State(initialValue: settings)
        _store = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(store)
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
