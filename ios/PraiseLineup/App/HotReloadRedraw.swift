#if PL_HOT_RELOAD
    import SwiftUI

    /// Hot reload builds only (ios/Tools/hot_reload.sh): stoke's loader posts PLHotReloadRedraw, the name .stoke.json gives it, twice for
    /// each load. With `phase` "unload", before the new code loads, the root's content leaves the screen; with `phase` "load", after, it
    /// comes back with a new identity, so every view runs its body again with the replaced code. The models live above the root, in
    /// PraiseLineupApp, so the data stays; the screen goes back to the launched route, and an open sheet closes.
    ///
    /// The content must be gone before the new code loads: on iOS 27.0, a view still on screen whose body changed type, as an added or
    /// removed modifier changes it, ends the app the next time SwiftUI updates it (stoke's architecture document, section 5).
    struct HotReloadRedraw: ViewModifier {
        @State private var generation = 0
        @State private var unloaded = false

        func body(content: Content) -> some View {
            ZStack {
                if !unloaded {
                    content.id(generation)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PLHotReloadRedraw"))) { note in
                if note.userInfo?["phase"] as? String == "unload" {
                    unloaded = true
                } else {
                    unloaded = false
                    generation += 1
                }
            }
        }
    }
#endif
