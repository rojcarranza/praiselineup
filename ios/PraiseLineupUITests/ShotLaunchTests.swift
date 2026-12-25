import XCTest

/// Intent (the goal of issue #1336): the first song chart picture of a run always shows the song, never the welcome screen. A launch
/// without its route stands for the launch that came up on Welcome, which no run could be made to repeat.
final class ShotLaunchTests: UITestCase {
    private let landmark: (XCUIApplication) -> XCUIElement = { $0.buttons["Display"] }

    func testALaunchThatCameUpOnWelcomeIsMadeAgain() throws {
        var launches = 0
        let app = launchForPicture(landmark, timeout: 10) {
            launches += 1
            return launch(LaunchScenario(route: launches == 1 ? nil : "song-grace", freshRoot: true))
        }
        XCTAssertEqual(launches, 2)
        XCTAssertTrue(try XCTUnwrap(app).buttons["Display"].exists)
    }

    func testWelcomeOnBothLaunchesFailsAndGivesNoAppToPhotograph() {
        var launches = 0
        var app: XCUIApplication?
        XCTExpectFailure("Welcome on both launches") {
            app = launchForPicture(landmark, timeout: 5) {
                launches += 1
                return launch(LaunchScenario(freshRoot: true))
            }
        }
        XCTAssertEqual(launches, 2)
        XCTAssertNil(app)
    }
}
