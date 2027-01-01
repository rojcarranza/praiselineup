import XCTest

extension XCUIApplication {
    /// After a button that signs in (PLS-172): the sign-in sheet opens with Sign in with Apple first and Sign in with Google under
    /// it, and this taps one. A test run (`-plTestSignIn`) answers either with the server's test-only sign-in.
    func chooseSignIn(_ provider: String = "apple", file: StaticString = #filePath, line: UInt = #line) {
        let button = buttons["sign-in-\(provider)"]
        XCTAssertTrue(button.appears(within: 10), "the sign-in sheet offers sign-in-\(provider)", file: file, line: line)
        button.tap()
        // The sheet stays up until the person is signed in, with the app already drawn under it, and iOS can drop a tap made there.
        XCTAssertTrue(button.waitForNonExistence(timeout: 30), "signing in closes the sheet", file: file, line: line)
    }

    /// On Join with a code, taps Sign in, which opens the sign-in sheet. The code field takes the keyboard as the page slides in and the
    /// page's buttons move up above it; a tap made before that lands where Sign in was and opens nothing, which a loaded Mac makes likely
    /// (the nightly run, two iPhone tests, 2026-11-23, and OwnerAdminUITests, 2026-11-28). So this waits for the keyboard on the field
    /// first. A test that checks the sheet itself calls this; one that only needs to be signed in calls `signInFromInviteCode`.
    func openSignInSheetFromInviteCode(file: StaticString = #filePath, line: UInt = #line) {
        let field = textFields["invite-code"]
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 20), .completed, "the invite code field has the keyboard", file: file, line: line)
        let signIn = buttons["Sign in"]
        XCTAssertTrue(signIn.appears(within: 10), "Join with a code offers Sign in", file: file, line: line)
        // The page has moved when the button holds one place for two reads in a row.
        var last = signIn.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = signIn.frame
            if now == last { break }
            last = now
        }
        signIn.tap()
    }

    /// On Join with a code, taps Sign in once the page has settled and chooses a provider.
    func signInFromInviteCode(_ provider: String = "apple", file: StaticString = #filePath, line: UInt = #line) {
        openSignInSheetFromInviteCode(file: file, line: line)
        chooseSignIn(provider, file: file, line: line)
    }
}
