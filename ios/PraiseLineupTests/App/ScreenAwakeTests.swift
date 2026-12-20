// the screen kept awake while the app is on screen and auto-lock in the background

import SwiftUI
import UIKit
import XCTest

@testable import PraiseLineup

/// Intent (PRE-91, the captain): the app must not auto-lock while it is in use, because "while I'm playing the song or guitar,
/// suddenly my screen locks"; auto-lock comes back once the app goes to the background. Stage mode's screen staying awake
/// (PRD 6.1 F, tech spec 10) is the same rule.
@MainActor
final class ScreenAwakeTests: XCTestCase {
    func testTheAppOnScreenKeepsTheScreenAwakeAndTheBackgroundLetsItLock() {
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled, "the app on screen (this test's host) keeps the screen awake")
        ScreenAwake.follow(.background)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled, "in the background the phone locks as usual")
        ScreenAwake.follow(.inactive)
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled, "coming back, the app is on screen before it is active")
        ScreenAwake.follow(.active)
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled, "back in use, the screen stays awake")
    }
}
