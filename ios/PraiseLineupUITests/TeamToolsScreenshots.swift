import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): "screenshots show Team, Tools, Settings and Welcome on iPhone and iPad".
/// A harness like ChartStateScreenshots: it runs only with PL_SHOTS_DIR set (TEST_RUNNER_PL_SHOTS_DIR on xcodebuild),
/// photographs each page through the launch arguments, and PL_SHOTS_ONLY retakes a few by name. TEST_RUNNER_PL_SHOTS_BASELINES=check
/// compares them with the approved pictures instead (see ShotRun).
final class TeamToolsScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route: String
        var state = ""
        var extra: [String] = []
        var dark = false
        var tap: String?
        /// An identifier to type into, and the text.
        var type: (String, String)?
        var delay: TimeInterval = 1.5
        /// False for a state that moves, so an approved picture would not hold still.
        var steady = true
    }

    private static let shots: [Shot] = [
        Shot(name: "team", route: "team"),
        Shot(name: "team-dark", route: "team", dark: true),
        Shot(name: "team-schedule", route: "team-schedule"),
        Shot(name: "team-members", route: "team-members"),
        Shot(name: "team-member-view", route: "team", extra: ["-plIdentity", "member"]),
        Shot(name: "new-post", route: "team", tap: "New post", steady: false),
        Shot(name: "new-post-member", route: "team", extra: ["-plIdentity", "member"], tap: "New post", steady: false),
        Shot(name: "tools-metronome", route: "tools"),
        Shot(name: "tools-metronome-playing", route: "tools", tap: "Start click", delay: 2.2, steady: false),
        Shot(name: "tools-metronome-dark", route: "tools", dark: true),
        Shot(name: "tools-tuner", route: "tools-tuner", state: "tuner=demo"),
        Shot(name: "tools-tuner-dark", route: "tools-tuner", state: "tuner=demo", dark: true),
        Shot(name: "tools-tuner-held", route: "tools-tuner", state: "tuner=demo-held"),
        Shot(name: "tools-tuner-intune", route: "tools-tuner", state: "tuner=demo-intune"),
        Shot(name: "tools-tuner-finish", route: "tools-tuner", state: "tuner=demo-finish"),
        Shot(name: "tools-tuner-call", route: "tools-tuner", state: "tuner=demo-call"),
        Shot(name: "tools-tuner-all", route: "tools-tuner", state: "tuner=demo-all"),
        Shot(name: "settings", route: "settings"),
        Shot(name: "settings-dark", route: "settings", dark: true),
        Shot(name: "notifications", route: "notifications"),
        Shot(name: "notifications-dark", route: "notifications", dark: true),
        Shot(name: "welcome", route: "welcome"),
        Shot(name: "join", route: "join", type: ("invite-code", "rvs4k2")),
    ]

    func testLightDefault() throws { try photographTeamToolsSettingsAndWelcome(.lightDefault) }
    func testDarkDefault() throws { try photographTeamToolsSettingsAndWelcome(.darkDefault) }
    func testLightLargest() throws { try photographTeamToolsSettingsAndWelcome(.lightLargest) }
    func testDarkLargest() throws { try photographTeamToolsSettingsAndWelcome(.darkLargest) }

    private func photographTeamToolsSettingsAndWelcome(_ look: ShotVariant) throws {
        let run = try ShotRun.start(look)
        for shot in Self.shots where run.wants(shot.name) {
            for variant in run.variants(dark: shot.dark, steady: shot.steady) {
                XCUIDevice.shared.orientation = .portrait
                var args =
                    ["-plRoute", shot.route, "-plSilentAudio", "-smallestTextSize", "14", "-myPart", "Chords"]
                    + run.arguments(dark: shot.dark, variant: variant) + shot.extra
                if !shot.state.isEmpty { args += ["-plState", shot.state] }
                var arguments: [String] = args
                let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
                if let tap = shot.tap {
                    let button = app.buttons[tap]
                    XCTAssertTrue(button.appears(within: 5), "\(shot.name): no button \(tap)")
                    button.tap()
                }
                if let (identifier, text) = shot.type {
                    let field = app.textFields[identifier]
                    XCTAssertTrue(field.appears(within: 5), "\(shot.name): no field \(identifier)")
                    field.tap()
                    field.typeText(text)
                }
                Thread.sleep(forTimeInterval: shot.delay)
                var keyboardTop: CGFloat?
                if shot.type != nil {
                    let keys = app.otherElements.matching(identifier: "inputView").firstMatch
                    XCTAssertTrue(keys.appears(within: 5), "\(shot.name): no on-screen keys after typing")
                    if keys.exists { keyboardTop = keys.frame.minY }
                }
                try run.take(self, name: shot.name, harness: "team", legacyName: shot.name, variant: variant, keyboardTop: keyboardTop)
                app.terminate()
            }
        }
    }
}
