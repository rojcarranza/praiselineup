import SwiftUI
import UIKit

/// The screen stays awake while the app is on screen, so it never locks while someone plays from it (stage mode included);
/// auto-lock works as usual once the app goes to the background. `RootView` calls this each time the scene's phase changes.
enum ScreenAwake {
    @MainActor static func follow(_ phase: ScenePhase) {
        UIApplication.shared.isIdleTimerDisabled = phase != .background
    }
}
