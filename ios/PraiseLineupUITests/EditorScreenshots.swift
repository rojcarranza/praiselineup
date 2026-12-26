import XCTest

/// Intent (captain's plan PRE-9, piece 6): pictures of the song editor and the lineup editor on iPhone and iPad, "from the
/// wireframe in the design system's style". A harness like ChartStateScreenshots: it photographs each state through `-plRoute` and
/// `-plState` into the folder PL_SHOTS_DIR names (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) and is skipped without one.
/// PL_SHOTS_ONLY, a comma-separated list of names, retakes only those. TEST_RUNNER_PL_SHOTS_BASELINES=check compares them with
/// the approved pictures instead (see ShotRun).
final class EditorScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route: String
        var state = ""
        var dark = false
        /// Accessibility identifiers or labels to tap in turn before the picture.
        var taps: [String] = []
        var delay: TimeInterval = 1.5
        /// False for a state that moves, so an approved picture would not hold still.
        var steady = true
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
        Shot(name: "add-song-import", route: "library", taps: ["Add song", "add-song-import"]),
        Shot(name: "add-song-create", route: "library", taps: ["Add song", "add-song-create"]),
        Shot(name: "editor-pasted", route: "song-editor", state: "editor=pasted"),
    ]

    func testLightDefault() throws { try photographTheEditors(.lightDefault) }
    func testDarkDefault() throws { try photographTheEditors(.darkDefault) }
    func testLightLargest() throws { try photographTheEditors(.lightLargest) }
    func testDarkLargest() throws { try photographTheEditors(.darkLargest) }

    private func photographTheEditors(_ look: ShotVariant) throws {
        let run = try ShotRun.start(look)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        for shot in Self.shots where run.wants(shot.name) {
            for variant in run.variants(dark: shot.dark, steady: shot.steady) {
                XCUIDevice.shared.orientation = .portrait
                var args =
                    ["-plRoute", shot.route, "-smallestTextSize", "14", "-myPart", "Chords"] + run.arguments(dark: shot.dark, variant: variant)
                if !shot.state.isEmpty { args += ["-plState", shot.state] }
                var arguments: [String] = args
                let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
                let landmark =
                    shot.route == "song-editor"
                    ? app.buttons["Save"]
                    : shot.route == "lineup-editor"
                        ? app.buttons["Add from library"]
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
                try run.take(self, name: shot.name, harness: "editor", legacyName: "\(isPad ? "ipad" : "iphone")-\(shot.name)", variant: variant)
                app.terminate()
            }
        }
    }
}
