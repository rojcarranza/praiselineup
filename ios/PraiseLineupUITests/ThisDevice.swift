import XCTest

/// The device a UI test runs on, as the app's words name it: "iPad" on an iPad, "iPhone" on an iPhone. The test runner shares its
/// simulator with the app, so its own device is the one the person holds (PLS-612).
@MainActor var thisDevice: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

/// The device the test does not run on: no word on screen may name it.
@MainActor var otherDevice: String { thisDevice == "iPad" ? "iPhone" : "iPad" }

extension XCUIApplication {
    /// Every text or button on screen whose words say "this iPad" (or "this iPhone"), such as a footer or a dialog's message or button.
    func words(naming device: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "this \(device)"))
    }
}
