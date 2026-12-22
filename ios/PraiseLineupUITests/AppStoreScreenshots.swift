import XCTest

/// Intent (the App Store listing's follow-up task): "The App Store listing has screenshots in English and Dutch at the sizes App Store
/// Connect asks for, taken from the app's own screens." It photographs the listing's screens, in the order the listing shows them,
/// through the same `-plRoute` and `-plState` launch arguments as the other screenshot harnesses, in the language PL_STORE_LANGUAGE
/// names (`en` or `nl`), into the folder PL_STORE_SHOTS_DIR names (TEST_RUNNER_PL_STORE_SHOTS_DIR and TEST_RUNNER_PL_STORE_LANGUAGE to
/// xcodebuild). It is skipped without the folder, so the gate and the nightly run never take it. `ios/Tools/app_store_screenshots.sh`
/// runs it on each size App Store Connect asks for, with a clean status bar, and checks each picture's size.
final class AppStoreScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route: String
        var state = ""
    }

    /// The listing's screens, first to last: a chart with a chord's diagram, stage mode, This Sunday, the Key sheet that transposes,
    /// the Schedule, the team's feed, the tuner and the Library with the starter songs.
    private static let shots: [Shot] = [
        Shot(name: "01-chart", route: "song-grace", state: "sheet=chord:G"),
        Shot(name: "02-stage", route: "stage", state: "offline=1"),
        Shot(name: "03-sunday", route: "sunday", state: "announce=0,readySongs=holy+fount"),
        Shot(name: "04-key", route: "song-grace", state: "sheet=key"),
        Shot(name: "05-schedule", route: "schedule"),
        Shot(name: "06-feed", route: "team"),
        Shot(name: "07-tuner", route: "tools-tuner", state: "tuner=demo"),
        Shot(name: "08-library", route: "library"),
    ]

    func testPhotographTheAppStoreScreens() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["PL_STORE_SHOTS_DIR"], !path.isEmpty else {
            throw XCTSkip("PL_STORE_SHOTS_DIR is not set; this harness only runs on request")
        }
        let language = env["PL_STORE_LANGUAGE"] ?? "en"
        guard ["en", "nl"].contains(language) else { throw XCTSkip("PL_STORE_LANGUAGE is \(language); it is en or nl") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
        for shot in Self.shots {
            // A phone set to that language and region: the Mac can hand the simulator a forced 12-hour clock, which would put
            // "AM" after the service's time in Dutch, so the clock follows the region as it does on a phone that never changed it.
            // The starter songs fill the Library, which an iPad shows beside a song's chart.
            var args = [
                "-plRoute", shot.route, "-plSilentAudio", "-smallestTextSize", "14", "-myPart", "Chords", "-diagramInstrument", "Guitar",
                "-showStarterSongs", "1",
                "-appearance", "Light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
                "-AppleLanguages", "(\(language))", "-AppleLocale", language == "nl" ? "nl_NL" : "en_US",
                "-AppleICUForce12HourTime", "NO",
            ]
            if !shot.state.isEmpty { args += ["-plState", shot.state] }
            var arguments: [String] = args
            let app = launch(LaunchScenario(arguments: arguments, freshRoot: true))
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "\(shot.name): the app did not come to the front")
            // The routes open with a sheet or a page sliding in; this lets it come to rest before the picture.
            Thread.sleep(forTimeInterval: 2.5)
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("\(shot.name).png"))
            app.terminate()
        }
    }
}
