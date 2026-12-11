import Foundation

#if DEBUG && targetEnvironment(simulator)
    import ObjectiveC
#endif

/// Intent (issue #1168's goal): after a UI test saves a song it typed, its next taps keep their usual pace. On the iPad Pro 11 simulator the nightly
/// run's taps after that Save waited 60 seconds each, and a test that had to act within a held save failed.
///
/// Before and after each step XCTest waits until the app's animations are idle, for at most 60 seconds ("App animations complete notification not
/// received, will attempt to continue"). It counts them inside the app: one up for each `animationDidStart:` UIKit's `UIViewAnimationState` hears,
/// one down for each `animationDidStop:finished:`, never below zero. Now and then, as the keys go down with a screen that had a field in use, UIKit
/// frees the keys' animation state after it heard a start and before it heard that animation's stop, and the count stays above zero with nothing
/// animating, until some later stop it never matched brings it back: every step in between waited 60 seconds twice. `KeepKeysOnScreen` stopped
/// the keys going down as the harness types; they still go down when their field goes away, as they do for a person.
///
/// So a debug build on a simulator, while XCTest counts the app's animations, counts each animation state's own starts and stops too, and once
/// none of the states still alive has an animation running, it brings XCTest's count back to zero. While one runs, XCTest waits for it as before.
/// It replaces private UIKit methods and calls a private XCTest one, so it is left out of release builds and builds for a device.
enum IdleAfterLastAnimation {
    /// Called first as the app starts. A UI test's app gets XCTest's count only after it starts, so XCTest's test manager named in the app's
    /// environment is enough.
    static func applyIfTesting() {
        #if DEBUG && targetEnvironment(simulator)
            if notifier != nil || ProcessInfo.processInfo.environment["TESTMANAGERD_SIM_SOCK"] != nil { apply() }
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
        /// XCTest's count of the app's animations, there only while XCTest runs in the app: a UI test's app, or the unit tests' host.
        static var notifier: NSObject.Type? { NSClassFromString("XCTAnimationsIdleNotifier") as? NSObject.Type }

        /// Starts counting each animation state's starts and stops. Returns whether it counts them: under a UIKit that renamed the class or either
        /// method, a lost stop goes on holding XCTest.
        @discardableResult
        static func apply() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if applied { return true }
            guard let state = NSClassFromString("UIViewAnimationState"),
                let start = class_getInstanceMethod(state, NSSelectorFromString("animationDidStart:")),
                let stop = class_getInstanceMethod(state, NSSelectorFromString("animationDidStop:finished:"))
            else { return false }

            typealias Start = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
            let startSelector = method_getName(start)
            let originalStart = unsafeBitCast(method_getImplementation(start), to: Start.self)
            let countedStart: @convention(block) (AnyObject, AnyObject?) -> Void = { state, animation in
                originalStart(state, startSelector, animation)
                heard(state, start: true)
            }
            method_setImplementation(start, imp_implementationWithBlock(countedStart))

            typealias Stop = @convention(c) (AnyObject, Selector, AnyObject?, Bool) -> Void
            let stopSelector = method_getName(stop)
            let originalStop = unsafeBitCast(method_getImplementation(stop), to: Stop.self)
            let countedStop: @convention(block) (AnyObject, AnyObject?, Bool) -> Void = { state, animation, finished in
                originalStop(state, stopSelector, animation, finished)
                heard(state, start: false)
            }
            method_setImplementation(stop, imp_implementationWithBlock(countedStop))

            applied = true
            return true
        }

        private static let lock = NSLock()
        nonisolated(unsafe) private static var applied = false
        nonisolated(unsafe) private static var countKey: UInt8 = 0
        /// Animations started and not yet stopped, over every animation state still alive. Guarded by `lock`.
        nonisolated(unsafe) private static var running = 0

        /// One animation state's starts and stops, freed with the state. Guarded by `lock`.
        private final class Count {
            var starts = 0
            var stops = 0
            /// A state that heard more stops than starts runs nothing: UIKit sends a stop with no start for some animations.
            var running: Int { max(0, starts - stops) }

            /// Runs as UIKit frees the state, on whichever thread frees it.
            deinit {
                IdleAfterLastAnimation.lock.lock()
                IdleAfterLastAnimation.running -= running
                let none = IdleAfterLastAnimation.running == 0
                IdleAfterLastAnimation.lock.unlock()
                if none { IdleAfterLastAnimation.settleSoon() }
            }
        }

        private static func heard(_ state: AnyObject, start: Bool) {
            lock.lock()
            let count: Count
            if let kept = objc_getAssociatedObject(state, &countKey) as? Count {
                count = kept
            } else {
                count = Count()
                objc_setAssociatedObject(state, &countKey, count, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            }
            let before = count.running
            if start { count.starts += 1 } else { count.stops += 1 }
            running += count.running - before
            let none = running == 0
            lock.unlock()
            if none { settleSoon() }
        }

        /// On the main thread's next turn, after XCTest's own wrapper of the same method has counted, whichever of the two wraps the other.
        private static func settleSoon() {
            DispatchQueue.main.async { settle() }
        }

        /// While no animation runs, steps XCTest's count down to zero; its step to zero tells a waiting test the app is idle.
        private static func settle() {
            lock.lock()
            let none = running == 0
            lock.unlock()
            guard none, let notifier else { return }
            typealias Ask = @convention(c) (AnyObject, Selector) -> Bool
            typealias Tell = @convention(c) (AnyObject, Selector) -> Void
            let busy = NSSelectorFromString("isAnimationInProgress")
            let stopped = NSSelectorFromString("animationDidStop")
            guard notifier.responds(to: busy), notifier.responds(to: stopped) else { return }
            let ask = unsafeBitCast(class_getMethodImplementation(object_getClass(notifier), busy), to: Ask.self)
            let tell = unsafeBitCast(class_getMethodImplementation(object_getClass(notifier), stopped), to: Tell.self)
            // Bounded so that an XCTest whose stop stops counting down cannot hang the app.
            var steps = 0
            while ask(notifier, busy), steps < 1000 {
                tell(notifier, stopped)
                steps += 1
            }
        }
    #endif
}
