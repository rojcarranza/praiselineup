// Moved from ios/README.md, where this suite was described (README line 99):
//
// roles (the leader adds a role from the Sunday sheet, it shows on every date and can be filled, the Roles page under
// Members lists it editable for the leader and read-only for a member), the Settings rows that open a page
// (Notifications, Design system and its groups, upright and on its side), the words that name the device the person
// holds (`DeviceWordsUITests` and `GroupsUITests`: the Leave sheet and Add song's Choose from Photos say this iPad on
// an iPad and this phone on an iPhone, and the privacy policy names no device)

import XCTest

/// Intent (PLS-618, "On an iPad, every sentence outside Settings and the account questions that names the device says this iPad (or a
/// device-neutral word), and an iPhone keeps its words"): the privacy policy, one text for every device, names none. The Leave sheet and
/// Add song, which name the device the test runs on, are checked in `GroupsUITests`.
/// With PL_SHOTS_DIR set the page is photographed, for the pictures that go with the change.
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
