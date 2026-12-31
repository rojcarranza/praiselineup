import Domain
import SwiftUI
import UIKit

@main
struct PraiseLineupApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var appDelegate
    /// Every object the app is made of, built once (`AppDependencies`), and the objects in the environment of every screen and given again
    /// to every sheet and full-screen cover (`PLPresentationCarry`).
    @State private var deps: AppDependencies
    private let carry: PLPresentationCarry.Layer

    init() {
        let deps = AppDependencies.make()
        _deps = State(initialValue: deps)
        carry = PLPresentationCarry.Layer { AnyView($0.modifier(SharedObjects(deps: deps))) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                firstRun: FirstRunFlow(
                    route: deps.firstRunRoute, identity: deps.store.identity != nil, signedIn: deps.store.account != nil, inviteCode: deps.inviteCode)
            )
            // Inside the shared objects: it reads the store, the practice model and push.
            .schedulesPracticeReminder()
            .modifier(SharedObjects(deps: deps))
            .environment(\.plPresentationCarry, PLPresentationCarry().adding(carry))
            .preferredColorScheme(deps.settings.appearance.colorScheme)
            .tint(PLColor.accent)
            .onChange(of: deps.account.isSignedIn) { _, signedIn in if signedIn { deps.diagnostics?.flush() } }
            #if DEBUG
                .task { MacSmoke.start() }
            #endif
            #if PL_HOT_RELOAD
                .modifier(HotReloadRedraw())
            #endif
        }
    }
}

/// The objects every screen reads from the environment, put there in one place so the app's root and every sheet and full-screen cover
/// (`PLPresentationCarry`) get the same list.
struct SharedObjects: ViewModifier {
    let deps: AppDependencies

    func body(content: Content) -> some View {
        content
            .environment(deps.settings)
            .environment(deps.store)
            .environment(deps.account)
            .environment(deps.account.photos)
            .environment(deps.sync)
            .environment(deps.plus)
            .environment(deps.appStatus)
            .environment(PracticeModel.shared)
            .environment(deps.recentlyOpened)
            .environment(deps.libraryNav)
            .environment(deps.leaveGate)
            .environment(deps.drafts)
            .environment(deps.nav)
            .environment(deps.push)
            .environment(deps.calendar)
            .environment(deps.spotify)
            .environment(deps.playback)
            .environment(deps.appleMusic)
            .environment(deps.recordings)
            .environment(deps.chordTimer)
            .environment(\.songLaunch, deps.songLaunch)
            .environment(\.songEditorDemo, deps.songEditorDemo)
    }
}

extension PracticeModel {
    /// The one practice model of this launch, kept in the launch's data root.
    static let shared = PracticeModel(defaults: DataRoot.defaults)
}

/// Large titles in Newsreader Medium, inline titles in Figtree, on the linen background.
enum PLNavigationAppearance {
    @MainActor static func apply() {
        let large = UIFont(name: "Newsreader-Medium", size: PLText.displayL.token.size)
        let inline = UIFont(name: "Figtree-SemiBold", size: PLText.headline.token.size)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        if let large { appearance.largeTitleTextAttributes = [.font: large, .foregroundColor: PLColor.uiColor("text-primary")] }
        if let inline { appearance.titleTextAttributes = [.font: inline, .foregroundColor: PLColor.uiColor("text-primary")] }
        if let subtitle = UIFont(name: "Figtree-SemiBold", size: PLText.footnote.token.size) {
            appearance.largeSubtitleTextAttributes = [.font: subtitle, .foregroundColor: PLColor.uiColor("text-secondary")]
            appearance.subtitleTextAttributes = [.font: subtitle, .foregroundColor: PLColor.uiColor("text-secondary")]
        }
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}
