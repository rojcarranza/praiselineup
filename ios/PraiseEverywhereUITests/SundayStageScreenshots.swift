import XCTest

/// Intent (captain's plan PRE-9, piece 3 done-when): "screenshots show This Sunday as leader and member, each banner, and
/// stage mode on iPhone and iPad". A harness like ChartStateScreenshots: it photographs each state through `-peRoute` and
/// `-peState` into the folder PE_SHOTS_DIR names (TEST_RUNNER_PE_SHOTS_DIR to xcodebuild) and is skipped without one.
/// PE_SHOTS_ONLY, a comma-separated list of names, retakes only those.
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
        var delay: TimeInterval = 1.5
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
        Shot(name: "schedule-assign", route: "schedule", tap: "Edit Sunday 15 November"),
        Shot(name: "stage", route: "stage", state: "offline=1"),
        Shot(name: "stage-page-2", route: "stage", state: "offline=1", tap: "stage-next"),
        Shot(name: "stage-drums", route: "stage", part: "Drums"),
        Shot(name: "stage-vocals", route: "stage", state: "stageSong=4", part: "Vocals"),
        Shot(name: "stage-light", route: "stage", extra: ["-stageAppearance", "Light"]),
        Shot(name: "stage-landscape", route: "stage", landscape: true, padOnly: true),
        Shot(name: "stage-drums-landscape", route: "stage", part: "Drums", landscape: true, padOnly: true),
    ]

    func testPhotographThisSundayTheScheduleAndStageMode() throws {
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
            var args = ["-peRoute", shot.route, "-peResetStore", "-smallestTextSize", "14", "-myPart", shot.part,
                        "-appearance", shot.dark ? "Dark" : "Light"] + shot.extra
            if !shot.state.isEmpty { args += ["-peState", shot.state] }
            app.launchArguments = args
            app.launch()
            let landmark = shot.route == "stage" ? app.buttons["Hold to exit"] : shot.route == "schedule" ? app.staticTexts["Schedule"] : app.buttons["Start stage mode"]
            _ = landmark.waitForExistence(timeout: 10)
            if shot.name == "schedule-assign" { app.buttons["service-n15"].tap() }
            if let tap = shot.tap { app.descendants(matching: .any)[tap].firstMatch.tap() }
            Thread.sleep(forTimeInterval: shot.delay)
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try png.write(to: dir.appendingPathComponent("\(isPad ? "ipad" : "iphone")-\(shot.name).png"))
            app.terminate()
        }
    }

    /// Drives stage mode for the demo recording (started outside with `xcrun simctl io recordVideo`): Start stage mode, three taps
    /// on the right, one on the left, a tap and a short press on Hold to exit that do nothing, then the hold that leaves. Skipped
    /// without PE_DEMO=1 (TEST_RUNNER_PE_DEMO).
    func testDriveStageModeForTheDemo() throws {
        guard ProcessInfo.processInfo.environment["PE_DEMO"] == "1" else { throw XCTSkip("PE_DEMO is not set; this only drives the demo recording") }
        let app = XCUIApplication()
        app.launchArguments = ["-peRoute", "sunday", "-peResetStore", "-smallestTextSize", "14", "-myPart", "Chords", "-appearance", "Light",
                               "-peState", "announce=0,readySongs=holy+fount"]
        app.launch()
        let start = app.buttons["Start stage mode"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        start.tap()
        let hold = app.buttons["Hold to exit"]
        XCTAssertTrue(hold.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.5)
        for _ in 0..<3 { app.buttons["stage-next"].tap(); Thread.sleep(forTimeInterval: 1.2) }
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
