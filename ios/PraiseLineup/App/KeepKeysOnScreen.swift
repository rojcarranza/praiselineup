import Foundation

#if DEBUG && targetEnvironment(simulator)
    import ObjectiveC
#endif

/// Intent (issue #728's goal): a UI test that types keeps its usual pace afterwards. On the iPad Pro 11 simulator the first-run suite's
/// church admin rename test took about 50 seconds in most repeats and about 19 minutes in some.
///
/// The test harness types through a hardware keyboard it attaches for the typing. As it attaches, iOS 27 turns automatic minimizing of the
/// on-screen keys back on, whatever `keep_keys_on_screen.sh` set, and minimizes them; as it detaches, they come back. Now and then UIKit
/// frees an animation of the keys before it reports stopping. Before and after each step XCTest waits until the app's animations are idle,
/// for at most 60 seconds ("App animations complete notification not received, will attempt to continue"), and its count of the app's
/// running animations, kept by its automation session in the app or by accessibility, then never comes back to zero: every later step of
/// that test waited 60 seconds twice.
///
/// So a debug build on a simulator whose settings hold `plKeepKeysOnScreen`, which `keep_keys_on_screen.sh` writes, answers UIKit that
/// automatic minimizing is off, and the keys stay up while the harness types, as they do for a person typing on them. It replaces a private
/// UIKit method, so it is left out of release builds and builds for a device.
enum KeepKeysOnScreen {
    /// Called first as the app starts.
    static func applyIfAsked() {
        #if DEBUG && targetEnvironment(simulator)
            if UserDefaults.standard.bool(forKey: "plKeepKeysOnScreen") { apply() }
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
        /// Makes the keyboard's state manager and the keyboard itself answer that automatic minimizing is off. Returns whether both now do:
        /// under a UIKit that renamed either, the keys go on minimizing.
        @discardableResult
        static func apply() -> Bool {
            let getter = NSSelectorFromString("automaticMinimizationEnabled")
            let off: @convention(block) (AnyObject) -> Bool = { _ in false }
            let changed = ["_UIKeyboardStateManager", "UIKeyboardImpl"].filter { name in
                guard let type = NSClassFromString(name), let method = class_getInstanceMethod(type, getter) else { return false }
                method_setImplementation(method, imp_implementationWithBlock(off))
                return true
            }
            return changed.count == 2
        }
    #endif
}
