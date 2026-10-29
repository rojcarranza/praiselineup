import XCTest

/// Intent (captain's plan PRE-9, piece 2 done-when): "screenshots of each PRD 7.3 chart state on iPhone and iPad".
/// A harness rather than a check: it photographs each state through the app's `-peRoute` / `-peState` launch arguments
/// into the folder PE_SHOTS_DIR names (pass it as TEST_RUNNER_PE_SHOTS_DIR to xcodebuild) and is skipped without one,
/// so the ordinary gate never runs it. Landscape and iPad-only states run on an iPad. PE_SHOTS_ONLY, a comma-separated
/// list of shot names, retakes only those.
final class ChartStateScreenshots: XCTestCase {
    private struct Shot {
        var name: String
        var route = "song-grace"
        var state = ""
        var extra: [String] = []
        var dark = false
        var landscape = false
        var padOnly = false
        var tap: String?
        var delay: TimeInterval = 1.5
    }

    private static let shots: [Shot] = [
        Shot(name: "chart"),
        Shot(name: "chart-dark", dark: true),
        Shot(name: "capo", state: "key=A,capo=2"),
        Shot(name: "not-team-key", state: "key=A"),
        Shot(name: "lyrics-only", state: "lyricsOnly=1"),
        Shot(name: "chord-sheet", state: "sheet=chord:G"),
        Shot(name: "chord-sheet-dark", state: "sheet=chord:G", dark: true),
        Shot(name: "key-sheet", state: "sheet=key"),
        Shot(name: "capo-sheet", state: "key=A,capo=2,sheet=capo"),
        Shot(name: "display-sheet", state: "sheet=display"),
        Shot(name: "playing-auto-scroll", state: "playing=1,autoScroll=1", delay: 6),
        Shot(name: "playing-dark", state: "playing=1,autoScroll=1", dark: true, delay: 6),
        Shot(name: "practice-tempo", state: "playing=1,practice=60", delay: 3),
        Shot(name: "count-in", route: "song-well", state: "playing=1", delay: 2),
        Shot(name: "notes-hidden", state: "notes=0"),
        Shot(name: "pages", route: "song-holy", state: "smallest=20"),
        Shot(name: "pages-page-2", route: "song-holy", state: "smallest=20,page=1", delay: 2.5),
        Shot(name: "fit-off", state: "fit=0,size=24"),
        Shot(name: "columns-2", state: "columns=2", padOnly: true),
        Shot(name: "focus", state: "focus=1", padOnly: true, delay: 2.5),
        Shot(name: "drums", extra: ["-myPart", "Drums"]),
        Shot(name: "ready", state: "ready=1"),
        Shot(name: "holy", route: "song-holy"),
        Shot(name: "library", route: "library"),
        Shot(name: "library-dark", route: "library", dark: true),
        Shot(name: "add-song", route: "library", tap: "Add song"),
        Shot(name: "combine", route: "combine"),
        Shot(name: "landscape-chart", landscape: true, padOnly: true),
        Shot(name: "landscape-columns-2", state: "columns=2", landscape: true, padOnly: true),
        Shot(name: "landscape-holy", route: "song-holy", landscape: true, padOnly: true),
        Shot(name: "landscape-focus", state: "focus=1", landscape: true, padOnly: true, delay: 2.5),
        Shot(name: "landscape-playing", state: "playing=1,autoScroll=1", landscape: true, padOnly: true, delay: 6),
        Shot(name: "landscape-dark", dark: true, landscape: true, padOnly: true),
    ]

    func testPhotographEveryChartState() throws {
        guard let folder = ProcessInfo.processInfo.environment["PE_SHOTS_DIR"], !folder.isEmpty else {
            throw XCTSkip("PE_SHOTS_DIR is not set; this harness only runs on request")
        }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let only = (ProcessInfo.processInfo.environment["PE_SHOTS_ONLY"] ?? "").split(separator: ",").map(String.init)
        for shot in Self.shots where (isPad || !shot.padOnly) && (only.isEmpty || only.contains(shot.name)) {
            XCUIDevice.shared.orientation = shot.landscape ? .landscapeLeft : .portrait
            let app = XCUIApplication()
            var args = ["-peRoute", shot.route, "-peResetStore", "-smallestTextSize", "14", "-myPart", "Chords",
                        "-appearance", shot.dark ? "Dark" : "Light"] + shot.extra
            if !shot.state.isEmpty { args += ["-peState", shot.state] }
            app.launchArguments = args
            app.launch()
            let landmark = shot.route == "library" ? app.buttons["Add song"] : shot.route == "combine" ? app.buttons["Save"] : app.buttons["Display"]
            _ = landmark.waitForExistence(timeout: 10)
            if let tap = shot.tap { app.buttons[tap].firstMatch.tap() }
            Thread.sleep(forTimeInterval: shot.delay)
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: dir.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(shot.name).png"))
            app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
