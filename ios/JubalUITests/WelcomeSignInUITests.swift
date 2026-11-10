import XCTest

/// Intent (PLS-41, the captain's words: "i tried to login using my existing account but I can't see login yet"): Welcome on a fresh install
/// offers a sign-in for an existing account next to Get started and the invite code. No server is needed to see it.
final class WelcomeSignInUITests: UITestCase {
    func testWelcomeOffersSignInForAnExistingAccount() {
        let app = XCUIApplication()
        app.launchArguments = ["-peResetStore", "-peRoute", "welcome", "-appearance", "Dark"]
        app.launch()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["I have an invite code"].exists)
        let signIn = app.buttons["I already have an account"]
        XCTAssertTrue(signIn.exists, "a returning person sees the sign-in on Welcome")
        XCTAssertTrue(signIn.isHittable)
        if let dir = ProcessInfo.processInfo.environment["JB_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("welcome.png"))
        }
    }
}
