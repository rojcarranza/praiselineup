import XCTest

extension XCUIApplication {
    /// After a button that signs in (PLS-172): the sign-in sheet opens with Sign in with Apple first and Sign in with Google under
    /// it, and this taps one. A test run (`-plTestSignIn`) answers either with the server's test-only sign-in.
    func chooseSignIn(_ provider: String = "apple", file: StaticString = #filePath, line: UInt = #line) {
        let button = buttons["sign-in-\(provider)"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the sign-in sheet offers sign-in-\(provider)", file: file, line: line)
        button.tap()
    }
}
