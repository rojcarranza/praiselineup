import ObjectiveC
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (issue #1168's goal): after a UI test saves a song it typed, its next taps keep their usual pace. XCTest waits before and after each step
/// until its count of the app's animations reads idle, and now and then UIKit leaves a start in that count whose stop never comes, as it frees the
/// keys' animation state when the keys go down with a screen. These tests read XCTest's own count, which XCTest keeps in the unit tests' host too.
#if DEBUG && targetEnvironment(simulator)
    @MainActor
    final class IdleAfterLastAnimationTests: XCTestCase {
        /// The start UIKit's lost stop leaves behind no longer holds XCTest once the app's last running animation ends. UIKit loses one only now and
        /// then, and removing or freeing a view mid-animation stops its animations, so the test adds that start to XCTest's count as the loss does.
        func testALostStopNoLongerHoldsXCTestOnceTheLastAnimationEnds() throws {
            let (notifier, window) = try prepare()
            defer {
                window.isHidden = true
                // Leaves the count as it was for the next test, when the fix failed to.
                for _ in 0..<10 where busy(notifier) { tell(notifier, "animationDidStop") }
            }
            tell(notifier, "animationDidStart")
            XCTAssertTrue(busy(notifier), "XCTest's count took no start")
            let fade = animate(in: window, for: 0.3)
            XCTAssertTrue(spin(until: { fade.ended }), "the fade never ended")
            XCTAssertTrue(spin(until: { !self.busy(notifier) }), "XCTest still counts an animation after the last one ended, so each step would wait 60 s")
        }

        /// XCTest still waits for an animation that runs on after another one ends.
        func testXCTestStillWaitsForAnAnimationStillRunning() throws {
            let (notifier, window) = try prepare()
            defer { window.isHidden = true }
            let short = animate(in: window, for: 0.2)
            let long = animate(in: window, for: 2)
            XCTAssertTrue(spin(until: { short.ended }), "the short fade never ended")
            spin(for: 0.2)
            XCTAssertFalse(long.ended)
            XCTAssertTrue(busy(notifier), "XCTest read idle while an animation still ran, so a step would act on a moving screen")
            XCTAssertTrue(spin(until: { long.ended && !self.busy(notifier) }), "XCTest never read idle after the long fade ended")
        }

        /// XCTest's count, idle, and a window of the test's own to animate in.
        private func prepare() throws -> (NSObject.Type, UIWindow) {
            XCTAssertTrue(
                IdleAfterLastAnimation.apply(), "this simulator's UIKit lacks a method IdleAfterLastAnimation counts, so a lost stop holds XCTest again")
            let notifier = try XCTUnwrap(IdleAfterLastAnimation.notifier, "XCTest keeps no count of the host's animations")
            XCTAssertTrue(spin(until: { !self.busy(notifier) }), "the host app kept animating, so its count says nothing")
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            window.isHidden = false
            return (notifier, window)
        }

        private final class Ended { var ended = false }

        /// Fades a view of its own, in a UIView animation as UIKit's keys use.
        private func animate(in window: UIWindow, for seconds: TimeInterval) -> Ended {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
            window.addSubview(view)
            let fade = Ended()
            UIView.animate(withDuration: seconds, animations: { view.alpha = 0.2 }, completion: { _ in fade.ended = true })
            return fade
        }

        private func busy(_ notifier: NSObject.Type) -> Bool {
            typealias Ask = @convention(c) (AnyObject, Selector) -> Bool
            let selector = NSSelectorFromString("isAnimationInProgress")
            return unsafeBitCast(class_getMethodImplementation(object_getClass(notifier), selector), to: Ask.self)(notifier, selector)
        }

        private func tell(_ notifier: NSObject.Type, _ name: String) {
            typealias Tell = @convention(c) (AnyObject, Selector) -> Void
            let selector = NSSelectorFromString(name)
            unsafeBitCast(class_getMethodImplementation(object_getClass(notifier), selector), to: Tell.self)(notifier, selector)
        }

        private func spin(for seconds: TimeInterval) {
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        }

        private func spin(until done: () -> Bool, within seconds: TimeInterval = 10) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !done(), Date() < end { spin(for: 0.05) }
            return done()
        }
    }
#endif
