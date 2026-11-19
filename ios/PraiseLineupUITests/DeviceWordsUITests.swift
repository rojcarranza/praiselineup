import XCTest

/// Intent (PLS-618, "On an iPad, every sentence outside Settings and the account questions that names the device says this iPad (or a
/// device-neutral word), and an iPhone keeps its words"): the Notifications page, once notifications are on, names the device the test
/// runs on, and the privacy policy, one text for every device, names none. The Leave sheet and Add song are checked in `GroupsUITests`.
/// With PL_SHOTS_DIR set each page is photographed, for the pictures that go with the change.
final class DeviceWordsUITests: UITestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ route: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", route, "-plResetStore", "-myPart", "Chords", "-smallestTextSize", "14", "-appearance", "Light"]
        app.launch()
        return app
    }

    private func shoot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"], !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    func testNotificationsThatAreOnNameTheDeviceThePersonHolds() {
        let app = launch("notifications")
        let access = app.descendants(matching: .any)["notifications-access"]
        XCTAssertTrue(access.waitForExistence(timeout: 15), "Notifications did not open")
        let on = app.staticTexts["Notifications are on"]
        if !on.waitForExistence(timeout: 3) { // a simulator that already allowed them is not asked twice
            access.tap()
            // iOS 27 lists each of the question's buttons twice, one inside the other on the same spot, so the tap takes the first.
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
            XCTAssertTrue(allow.waitForExistence(timeout: 90), "the system did not ask for permission") // a just-made simulator takes its time
            allow.tap()
        }
        XCTAssertTrue(on.waitForExistence(timeout: 15), "notifications are not on")
        shoot("notifications-on")
        XCTAssertTrue(app.words("Allowed for this \(thisDeviceWord) in the Settings app").firstMatch.exists,
                      "the row says notifications are allowed for this \(thisDeviceWord)")
        XCTAssertEqual(app.wordsNamingAnotherDevice.count, 0, "no words on Notifications name another device")
    }

    func testThePrivacyPolicyNamesNoDevice() {
        let app = launch("settings")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15), "Settings did not open")
        // A row reads its title, then whatever else it shows.
        let contact = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Contact and privacy", "Contact and privacy, ")).firstMatch
        XCTAssertTrue(contact.waitForExistence(timeout: 10), "Settings has no Contact and privacy row")
        contact.tap()
        let policy = app.buttons["privacy-policy"]
        XCTAssertTrue(policy.waitForExistence(timeout: 10), "Contact and privacy has no Privacy policy row")
        policy.tap()
        XCTAssertTrue(app.navigationBars["Privacy policy"].waitForExistence(timeout: 10), "Privacy policy did not open")
        shoot("privacy-policy")
        XCTAssertTrue(app.staticTexts["Just me stays on your device"].exists, "the policy says Just me stays on your device")
        XCTAssertTrue(app.words("Start over erases everything on this device.").firstMatch.exists, "the policy says Start over erases this device")
        for device in ["phone", "iPad"] { // "phone" also finds "iPhone"
            XCTAssertEqual(app.words(device).count, 0, "the policy names no \(device)")
        }
    }
}
