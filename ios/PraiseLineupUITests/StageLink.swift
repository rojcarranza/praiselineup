import XCTest
import notify

extension XCTestCase {
    /// Asks for stage mode the way a tapped widget does.
    @MainActor func openStageModesLink() throws { XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "praiselineup://stage"))) }

    /// Runs `step` with the simulator's own Slow Animations switch on, for a step that has to fall while something is still on its way: a tenth
    /// of the speed leaves seconds where a person's phone has a third of one. The switch is the whole simulator's, so it goes off in the end
    /// even when the step fails.
    @MainActor func withSlowAnimations(_ step: () throws -> Void) rethrows {
        addTeardownBlock { Self.slowAnimations(false) }
        Self.slowAnimations(true)
        try step()
        Self.slowAnimations(false)
    }

    private nonisolated static func slowAnimations(_ on: Bool) {
        let name = "com.apple.UIKit.SimulatorSlowMotionAnimationState"
        var token: Int32 = 0
        guard notify_register_check(name, &token) == NOTIFY_STATUS_OK else { return }
        notify_set_state(token, on ? 1 : 0)
        notify_post(name)
        notify_cancel(token)
    }
}
