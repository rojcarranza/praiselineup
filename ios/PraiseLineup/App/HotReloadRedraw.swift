#if PL_HOT_RELOAD
    import SwiftUI

    /// Hot reload builds only (ios/Tools/hot_reload.sh): after the injected dylib swaps in new code, SwiftUI keeps drawing what it drew,
    /// so the app's root takes a new identity and every view runs its body again. The dylib posts PLHotReloadRedraw only once its shape
    /// check passed: a view whose body now returns another type than the app was built with crashes the app when drawn. The models live above the root, in PraiseLineupApp,
    /// so the data stays; the screen goes back to the launched route, and an open sheet closes.
    struct HotReloadRedraw: ViewModifier {
        @State private var generation = 0

        func body(content: Content) -> some View {
            content
                .id(generation)
                .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PLHotReloadRedraw"))) { _ in generation += 1 }
        }
    }
#endif
