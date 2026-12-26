import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "screenshots show This Sunday as leader and member, each banner, and
/// stage mode on iPhone and iPad". A harness like ChartStateScreenshots: it photographs each state through `-plRoute` and
/// `-plState` into the folder PL_SHOTS_DIR names (TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) and is skipped without one.
/// PL_SHOTS_ONLY, a comma-separated list of names, retakes only those. TEST_RUNNER_PL_SHOTS_BASELINES=check compares them with
/// the approved pictures instead (see ShotRun).
final class SundayStageScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route = "sunday"
        var state = ""
        var part = "Chords"
        var extra: [String] = []
        var dark = false
        var landscape = false
        var padOnly = false
        var tap: String?
        /// A date to open before `tap`, and a second tap after it.
        var open: String?
        var thenTap: String?
        var delay: TimeInterval = 1.5
        /// False for a state that moves, so an approved picture would not hold still.
        var steady = true
    }

    private static let shots: [Shot] = [
        Shot(name: "sunday-leader"),
        Shot(name: "sunday-member", state: "me=member,announce=0,readySongs=holy+fount"),
        Shot(name: "sunday-scheduled", state: "announce=0,readySongs=holy+fount+vision"),
        Shot(name: "sunday-unscheduled", state: "announce=0,unscheduled=1"),
        Shot(name: "sunday-offline", state: "offline=1,announce=0"),
        Shot(name: "sunday-ready", state: "announce=0,readySongs=holy+fount+vision+well+grace"),
        Shot(name: "sunday-drums", state: "me=Ruth Jansen,announce=0", part: "Drums"),
        Shot(name: "sunday-dark", dark: true),
        Shot(name: "schedule-leader", route: "schedule"),
        Shot(name: "schedule-member", route: "schedule", state: "me=member"),
        Shot(name: "schedule-assign", route: "schedule", tap: "Edit Sunday 15 November", open: "service-n15"),
        // Away dates (PLS-327): Ruth marked the 15th away, so the leader sees it on the date, in the rota editor and on her chip; Daniel's own
        // sheet holds his range. The sheet's pickers start on today, so it is not steady.
        Shot(
            name: "schedule-away-leader", route: "schedule", state: "away=Ruth Jansen:2026-11-14:2026-11-16", tap: "Fold Sunday 1 November", open: "service-n15"
        ),
        Shot(
            name: "schedule-away-assign", route: "schedule", state: "away=Ruth Jansen:2026-11-14:2026-11-16", tap: "Edit Sunday 15 November",
            open: "service-n15", thenTap: "assign-Drums"),
        Shot(name: "schedule-away-member", route: "schedule", state: "me=member,away=Daniel Bakker:2036-12-20:2036-12-27", tap: "away-dates", steady: false),
        Shot(name: "stage", route: "stage", state: "offline=1"),
        Shot(name: "stage-page-2", route: "stage", state: "offline=1", tap: "stage-next"),
        Shot(name: "stage-drums", route: "stage", part: "Drums"),
        Shot(name: "stage-vocals", route: "stage", state: "stageSong=4", part: "Vocals"),
        Shot(name: "stage-light", route: "stage", extra: ["-stageLook", "Light"]),
        // PLS-329: the Pad button on, naming the key it plays; the pad plays into memory.
        Shot(name: "stage-pad", route: "stage", state: "offline=1", extra: ["-plSilentAudio"], tap: "stage-pad"),
        Shot(name: "stage-landscape", route: "stage", landscape: true, padOnly: true),
        Shot(name: "stage-drums-landscape", route: "stage", part: "Drums", landscape: true, padOnly: true),
    ]

    func testLightDefault() throws { try photographThisSundayTheScheduleAndStageMode(.lightDefault) }
    func testDarkDefault() throws { try photographThisSundayTheScheduleAndStageMode(.darkDefault) }
    func testLightLargest() throws { try photographThisSundayTheScheduleAndStageMode(.lightLargest) }
    func testDarkLargest() throws { try photographThisSundayTheScheduleAndStageMode(.darkLargest) }

    private func photographThisSundayTheScheduleAndStageMode(_ look: ShotVariant) throws {
        let run = try ShotRun.start(look)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        for shot in Self.shots where (isPad || !shot.padOnly) && run.wants(shot.name) {
            for variant in run.variants(dark: shot.dark, steady: shot.steady) {
                XCUIDevice.shared.orientation = shot.landscape ? .landscapeLeft : .portrait
                var args =
                    ["-plRoute", shot.route, "-smallestTextSize", "14", "-myPart", shot.part]
                    + run.arguments(dark: shot.dark, variant: variant) + shot.extra
                if !shot.state.isEmpty { args += ["-plState", shot.state] }
                var arguments: [String] = args
                let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
                let landmark =
                    shot.route == "stage"
                    ? app.buttons["Hold to exit"] : shot.route == "schedule" ? app.staticTexts["Schedule"] : app.buttons["Start stage mode"]
                _ = landmark.waitForExistence(timeout: 10)
                if let open = shot.open { app.buttons[open].tap() }
                if let tap = shot.tap { app.descendants(matching: .any)[tap].firstMatch.tap() }
                if let then = shot.thenTap {
                    let next = app.descendants(matching: .any)[then].firstMatch
                    _ = next.waitForExistence(timeout: 5)
                    next.tap()
                }
                Thread.sleep(forTimeInterval: shot.delay)
                try run.take(self, name: shot.name, harness: "sunday", legacyName: "\(isPad ? "ipad" : "iphone")-\(shot.name)", variant: variant)
                app.terminate()
            }
        }
    }

    /// Drives stage mode for the demo recording (started outside with `xcrun simctl io recordVideo`): Start stage mode, three taps
    /// on the right, one on the left, a tap and a short press on Hold to exit that do nothing, then the hold that leaves. Skipped
    /// without PL_DEMO=1 (TEST_RUNNER_PL_DEMO).
    func testDriveStageModeForTheDemo() throws {
        guard ProcessInfo.processInfo.environment["PL_DEMO"] == "1" else { throw XCTSkip("PL_DEMO is not set; this only drives the demo recording") }
        let app = launch(
            LaunchScenario(
                arguments: [
                    "-plRoute", "sunday", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", "Light",
                    "-plState", "announce=0,readySongs=holy+fount",
                ], freshRoot: true))
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        start.tap()
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        for _ in 0..<3 {
            app.buttons["stage-next"].tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
        app.buttons["stage-previous"].tap()
        Thread.sleep(forTimeInterval: 1.2)
        hold.tap()
        Thread.sleep(forTimeInterval: 0.8)
        hold.press(forDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.8)
        hold.press(forDuration: 1.3)
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        app.terminate()
    }
}
