// first run (live against the test server with its test sign-in: create a church, join by code, members, hand-over
// and Delete my account, how This Sunday and the Schedule name the leader, and a session the server ends on This
// Sunday going back to Welcome; skipped when the server is unreachable)

import XCTest

/// The erasing sign-out and account deletion, against the local server as the rest of `FirstRunUITests`.
extension FirstRunUITests {
    /// Intent (Sign out's and Delete my account's "erase this iPhone", the privacy page's "Start over erases everything on this device"): a
    /// sign-out or an account deletion that erases this device leaves none of the display choices behind, as Start over does.
    func testSignOutAndDeleteThatEraseLeaveNoDisplayChoiceBehind() {
        let id = "ui-erase-\(UUID().uuidString.prefix(8))"
        let leader = signInThroughAPI(id, name: "Anna Visser")
        _ = makeChurch(for: leader)
        defer { _ = api("DELETE", "me", token: leader.token) }
        for (ask, erase) in [("sign-out", "sign-out-erase"), ("delete-account", "delete-erase")] {
            let app = launch(id, name: "Anna Visser", extra: ["-plRoute", "settings"], readsDeviceChoices: true)
            app.buttons["I have an invite code"].tap()
            app.signInFromInviteCode()
            XCTAssertTrue(app.buttons["rename-group"].waitForExistence(timeout: 20), "signed in, Settings shows the leader's church")
            app.chooseDisplayChoices()
            shoot(app, "\(erase)-chosen")
            let button = app.buttons[ask]
            app.reveal(button)
            button.tap()
            let confirm = app.buttons.matching(identifier: erase).firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 5), "\(ask) asks what stays")
            confirm.tap()
            XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 20), "\(erase) shows Welcome")
            XCTAssertTrue(app.closeIconAlert(), "\(erase) puts back Volt by day's app icon")
            app.openSettingsAsJustMe()
            shoot(app, "\(erase)-after")
            app.assertNewInstallChoices("after \(erase)")
        }
    }
}
