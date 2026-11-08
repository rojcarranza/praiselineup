import XCTest

/// Intent (captain's plan PRE-9, piece 4 done-when): "screenshots show Team, Tools, Settings and Welcome on iPhone and iPad".
/// A harness like ChartStateScreenshots: it runs only with PE_SHOTS_DIR set (TEST_RUNNER_PE_SHOTS_DIR on xcodebuild),
/// photographs each page through the launch arguments, and PE_SHOTS_ONLY retakes a few by name.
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
    }

    private static let shots: [Shot] = [
        Shot(name: "team", route: "team"),
        Shot(name: "team-dark", route: "team", dark: true),
        Shot(name: "team-schedule", route: "team-schedule"),
        Shot(name: "team-members", route: "team-members"),
        Shot(name: "team-member-view", route: "team", extra: ["-peIdentity", "member"]),
        Shot(name: "new-post", route: "team", tap: "New post"),
        Shot(name: "new-post-member", route: "team", extra: ["-peIdentity", "member"], tap: "New post"),
        Shot(name: "tools-metronome", route: "tools"),
        Shot(name: "tools-metronome-playing", route: "tools", tap: "Start click", delay: 2.2),
        Shot(name: "tools-metronome-dark", route: "tools", dark: true),
        Shot(name: "tools-tuner", route: "tools-tuner", state: "tuner=demo"),
        Shot(name: "tools-tuner-dark", route: "tools-tuner", state: "tuner=demo", dark: true),
        Shot(name: "tools-player", route: "tools-player", state: "audio=demo"),
        Shot(name: "tools-player-playing", route: "tools-player", state: "audio=demo", tap: "Play", delay: 3),
        Shot(name: "tools-player-dark", route: "tools-player", state: "audio=demo", dark: true),
        Shot(name: "settings", route: "settings"),
        Shot(name: "settings-dark", route: "settings", dark: true),
        Shot(name: "notifications", route: "notifications"),
        Shot(name: "notifications-dark", route: "notifications", dark: true),
        Shot(name: "welcome", route: "welcome"),
        Shot(name: "join", route: "join", type: ("invite-code", "rvs4k2")),
    ]

    func testPhotographTeamToolsSettingsAndWelcome() throws {
        guard let folder = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"], !folder.isEmpty else {
            throw XCTSkip("PE_SHOTS_DIR is not set; this harness only runs on request")
        }
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let only = (ProcessInfo.processInfo.environment["PE_SHOTS_ONLY"] ?? "").split(separator: ",").map(String.init)
        for shot in Self.shots where only.isEmpty || only.contains(shot.name) {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            var args = ["-peRoute", shot.route, "-peResetStore", "-peSilentAudio", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", shot.dark ? "Dark" : "Light"] + shot.extra
            if !shot.state.isEmpty { args += ["-peState", shot.state] }
            app.launchArguments = args
            app.launch()
            if let tap = shot.tap {
                let button = app.buttons[tap]
                XCTAssertTrue(button.waitForExistence(timeout: 5), "\(shot.name): no button \(tap)")
                button.tap()
            }
            if let (identifier, text) = shot.type {
                let field = app.textFields[identifier]
                XCTAssertTrue(field.waitForExistence(timeout: 5), "\(shot.name): no field \(identifier)")
                field.tap()
                field.typeText(text)
            }
            Thread.sleep(forTimeInterval: shot.delay)
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: dir.appendingPathComponent("\(shot.name).png"))
            app.terminate()
        }
    }
}
