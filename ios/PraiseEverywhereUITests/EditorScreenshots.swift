import XCTest

/// Intent (captain's plan PRE-9, piece 6): pictures of the song editor and the lineup editor on iPhone and iPad, "from the
/// wireframe in the design system's style". A harness like ChartStateScreenshots: it photographs each state through `-peRoute` and
/// `-peState` into the folder PE_SHOTS_DIR names (TEST_RUNNER_PE_SHOTS_DIR to xcodebuild) and is skipped without one.
/// PE_SHOTS_ONLY, a comma-separated list of names, retakes only those.
final class EditorScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route: String
        var state = ""
        var dark = false
        /// Accessibility identifiers or labels to tap in turn before the picture.
        var taps: [String] = []
        var delay: TimeInterval = 1.5
    }

    private static let shots: [Shot] = [
        Shot(name: "song-editor-empty", route: "song-editor"),
        Shot(name: "song-editor-sample", route: "song-editor", state: "editor=sample"),
        Shot(name: "song-editor-sample-dark", route: "song-editor", state: "editor=sample", dark: true),
        Shot(name: "lineup-editor", route: "lineup-editor"),
        Shot(name: "lineup-editor-song", route: "lineup-editor", taps: ["lineup-grace"]),
        // Every starter hymn is in the sample lineup, so one comes out first and the sheet has a song to show.
        Shot(name: "lineup-editor-add", route: "lineup-editor", taps: ["Remove Amazing Grace", "Add from library"]),
        Shot(name: "lineup-editor-dark", route: "lineup-editor", dark: true),
        Shot(name: "sunday-edit-lineup", route: "sunday"),
        Shot(name: "add-song", route: "library", taps: ["Add song"]),
    ]

    func testPhotographTheEditors() throws {
        guard let folder = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"], !folder.isEmpty else {
            throw XCTSkip("PE_SHOTS_DIR is not set; this harness only runs on request")
        }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let only = (ProcessInfo.processInfo.environment["PE_SHOTS_ONLY"] ?? "").split(separator: ",").map(String.init)
        for shot in Self.shots where only.isEmpty || only.contains(shot.name) {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            var args = ["-peRoute", shot.route, "-peResetStore", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", shot.dark ? "Dark" : "Light"]
            if !shot.state.isEmpty { args += ["-peState", shot.state] }
            app.launchArguments = args
            app.launch()
            let landmark = shot.route == "song-editor" ? app.buttons["Save"] : shot.route == "lineup-editor" ? app.buttons["Add from library"]
                : shot.route == "library" ? app.buttons["Add song"] : app.buttons["Start stage mode"]
            _ = landmark.waitForExistence(timeout: 30)
            for tap in shot.taps {
                let target = app.descendants(matching: .any)[tap].firstMatch
                _ = target.waitForExistence(timeout: 5)
                for _ in 0..<20 where !target.isHittable { Thread.sleep(forTimeInterval: 0.25) }
                target.tap()
                Thread.sleep(forTimeInterval: 0.5)
            }
            Thread.sleep(forTimeInterval: shot.delay)
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: dir.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(shot.name).png"))
            app.terminate()
        }
    }
}
