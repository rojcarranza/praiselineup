#if PL_HOT_RELOAD
    import SwiftUI

    /// Hot reload builds only (ios/Tools/hot_reload.sh): stoke's loader posts PLHotReloadRedraw, the name .stoke.json gives it, after it
    /// loads new code. SwiftUI keeps what it drew until something changes, so the app's root takes a new identity and every view runs its
    /// body again with the replaced code. The models live above the root, in PraiseLineupApp, so the data stays; the screen goes back to
    /// the launched route, and an open sheet closes.
    struct HotReloadRedraw: ViewModifier {
        @State private var generation = 0

        func body(content: Content) -> some View {
            content
                .id(generation)
                .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PLHotReloadRedraw"))) { _ in generation += 1 }
        }
    }
#endif
