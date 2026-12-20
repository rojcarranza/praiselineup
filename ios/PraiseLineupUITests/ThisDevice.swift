import XCTest

/// The device a UI test runs on, as the app's words name it: "iPad" on an iPad, "iPhone" on an iPhone. The test runner shares its
/// simulator with the app, so its own device is the one the person holds (PLS-612).
@MainActor var thisDevice: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

/// The device the test does not run on: no word on screen may name it.
@MainActor var otherDevice: String { thisDevice == "iPad" ? "iPhone" : "iPad" }

/// The device a UI test runs on, as the sentences that call an iPhone "this phone" name it: "iPad" on an iPad, "phone" on an iPhone
/// (PLS-618).
@MainActor var thisDeviceWord: String { thisDevice == "iPad" ? "iPad" : "phone" }

extension XCUIApplication {
    /// Every text or button on screen whose words say "this iPad" (or "this iPhone"), such as a footer or a dialog's message or button.
    func words(naming device: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "this \(device)"))
    }

    /// Every text or button on screen whose words name a device the test does not run on: "this iPhone" or "this phone" on an iPad,
    /// "this iPad" on an iPhone (PLS-618).
    var wordsNamingAnotherDevice: XCUIElementQuery {
        let others = thisDevice == "iPad" ? ["this iPhone", "this phone"] : ["this iPad"]
        return descendants(matching: .any).matching(
            NSCompoundPredicate(orPredicateWithSubpredicates: others.map { NSPredicate(format: "label CONTAINS %@", $0) }))
    }

    /// Every text or button on screen whose words contain `words`, wherever a row or a section puts them in its label.
    func words(_ words: String) -> XCUIElementQuery {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words))
    }
}
