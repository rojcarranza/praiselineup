import XCTest

/// Intent (captain's plan PRE-9, piece 2 done-when): "screenshots of each PRD 7.3 chart state on iPhone and iPad".
/// A harness rather than a check: it photographs each state through the app's `-plRoute` / `-plState` launch arguments
/// into the folder PL_SHOTS_DIR names (pass it as TEST_RUNNER_PL_SHOTS_DIR to xcodebuild) and is skipped without one,
/// so the ordinary gate never runs it. With TEST_RUNNER_PL_SHOTS_BASELINES=check it instead compares every steady state, at the
/// default and the largest text size in light and dark, with the approved pictures in ios/ShotBaselines (see ShotRun). Landscape and iPad-only states run on an iPad. PL_SHOTS_ONLY, a comma-separated
/// list of shot names, retakes only those. PL_IMPORT_FILES, paths joined by `|`, feeds the import shots (PRE-9 piece 5):
/// the review of those files and the charts of the songs they hold.
final class ChartStateScreenshots: UITestCase {
    private struct Shot {
        var name: String
        var route = "song-grace"
        var state = ""
        var extra: [String] = []
        var dark = false
        /// The instrument the chord sheet and diagram strip draw for (PLS-332), named at launch so an earlier run's pick never shows.
        var instrument = "Guitar"
        var landscape = false
        var padOnly = false
        /// Buttons to tap in turn after launch, matched by the start of their label.
        var tap: String?
        var tap2: String?
        var tap3: String?
        var delay: TimeInterval = 1.5
        /// Launches with `-plImport` and the PL_IMPORT_FILES paths; `save` adds `-plImportSave` so the route can open an imported song.
        var imports = false
        var save = false
        /// False for a state that moves or depends on a file or the Files app, so an approved picture would not hold still.
        var steady = true
    }

    private static let shots: [Shot] = [
        Shot(name: "chart"),
        Shot(name: "chart-dark", dark: true),
        Shot(name: "capo", state: "key=A,capo=2"),
        Shot(name: "not-team-key", state: "key=A"),
        Shot(name: "lyrics-only", state: "lyricsOnly=1"),
        Shot(name: "chord-sheet", state: "sheet=chord:G"),
        Shot(name: "chord-sheet-dark", state: "sheet=chord:G", dark: true),
        Shot(name: "chord-sheet-barre", state: "sheet=chord:Gm7"),
        Shot(name: "chord-sheet-ukulele", state: "sheet=chord:G", instrument: "Ukulele"),
        Shot(name: "chord-sheet-piano", state: "sheet=chord:G", instrument: "Piano"),
        Shot(name: "chord-sheet-piano-dark", state: "sheet=chord:G", dark: true, instrument: "Piano"),
        Shot(name: "chord-sheet-piano-slash", state: "sheet=chord:D/F♯", instrument: "Piano"),
        Shot(name: "chord-sheet-piano-capo", state: "key=A,capo=2,sheet=chord:G", instrument: "Piano"),
        Shot(name: "key-sheet", state: "sheet=key"),
        Shot(name: "capo-sheet", state: "key=A,capo=2,sheet=capo"),
        Shot(name: "display-sheet", state: "sheet=display"),
        Shot(name: "playing-auto-scroll", state: "playing=1,autoScroll=1", delay: 2, steady: false),
        Shot(name: "playing-dark", state: "playing=1,autoScroll=1", dark: true, delay: 2, steady: false),
        Shot(name: "playing-bar-hidden", state: "playing=1", delay: 8, steady: false),
        Shot(name: "practice-tempo", state: "playing=1,practice=60", delay: 3, steady: false),
        Shot(name: "count-in", route: "song-well", state: "playing=1", delay: 2, steady: false),
        Shot(name: "notes-hidden", state: "notes=0"),
        Shot(name: "diagrams", state: "diagrams=1"),
        Shot(name: "diagrams-capo", state: "key=A,capo=2,diagrams=1"),
        Shot(name: "diagrams-ukulele", state: "diagrams=1", instrument: "Ukulele"),
        Shot(name: "diagrams-piano-capo", state: "key=A,capo=2,diagrams=1", instrument: "Piano"),
        Shot(name: "nashville", state: "nashville=1", steady: false),
        Shot(name: "nashville-capo", state: "key=A,capo=2,nashville=1", steady: false),
        Shot(name: "pages", route: "song-holy", state: "smallest=20"),
        Shot(name: "pages-page-2", route: "song-holy", state: "smallest=20,page=1", delay: 2.5),
        Shot(name: "fit-off", state: "fit=0,size=24"),
        Shot(name: "columns-2", state: "columns=2", padOnly: true),
        Shot(name: "focus", state: "focus=1", padOnly: true, delay: 2.5),
        Shot(name: "drums", extra: ["-myPart", "Drums"]),
        Shot(name: "drums-playing", state: "playing=1", extra: ["-myPart", "Drums"], delay: 8, steady: false),
        Shot(name: "holy", route: "song-holy"),
        Shot(name: "library", route: "library"),
        Shot(name: "library-dark", route: "library", dark: true),
        Shot(name: "add-song", route: "library", tap: "Add song"),
        Shot(name: "add-song-import", route: "library", tap: "Add song", tap2: "Import a chord sheet"),
        Shot(name: "add-song-create", route: "library", tap: "Add song", tap2: "Create a song"),
        // the Files picker takes a while to draw
        Shot(name: "import-picker", route: "library", tap: "Add song", tap2: "Import a chord sheet", tap3: "Files", delay: 8, steady: false),
        Shot(name: "combine", route: "combine"),
        Shot(name: "import-review", route: "import", delay: 2.5, imports: true, steady: false),
        Shot(name: "import-review-dark", route: "import", dark: true, delay: 2.5, imports: true, steady: false),
        Shot(name: "import-10000-reasons", route: "song-ccli-6016351", imports: true, save: true, steady: false),
        Shot(name: "import-gratitude", route: "song-ccli-7158417", imports: true, save: true, steady: false),
        Shot(name: "import-our-god", route: "song-ccli-5677416", imports: true, save: true, steady: false),
        Shot(name: "import-reckless-love", route: "song-ccli-7089641", imports: true, save: true, steady: false),
        Shot(name: "import-living-hope", route: "song-ccli-7106807", imports: true, save: true, steady: false),
        Shot(name: "import-library", route: "library", imports: true, save: true, steady: false),
        Shot(name: "landscape-chart", landscape: true, padOnly: true),
        Shot(name: "landscape-columns-2", state: "columns=2", landscape: true, padOnly: true),
        Shot(name: "landscape-holy", route: "song-holy", landscape: true, padOnly: true),
        Shot(name: "landscape-focus", state: "focus=1", landscape: true, padOnly: true, delay: 2.5),
        Shot(name: "landscape-playing", state: "playing=1,autoScroll=1", landscape: true, padOnly: true, delay: 2, steady: false),
        Shot(name: "landscape-dark", dark: true, landscape: true, padOnly: true),
    ]

    func testLightDefault() throws { try photographEveryChartState(.lightDefault) }
    func testDarkDefault() throws { try photographEveryChartState(.darkDefault) }
    func testLightLargest() throws { try photographEveryChartState(.lightLargest) }
    func testDarkLargest() throws { try photographEveryChartState(.darkLargest) }

    private func photographEveryChartState(_ look: ShotVariant) throws {
        let run = try ShotRun.start(look)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let importFiles = ProcessInfo.processInfo.environment["PL_IMPORT_FILES"] ?? ""
        for shot in Self.shots where (isPad || !shot.padOnly) && run.wants(shot.name) && (!shot.imports || !importFiles.isEmpty) {
            for variant in run.variants(dark: shot.dark, steady: shot.steady) {
                XCUIDevice.shared.orientation = shot.landscape ? .landscapeLeft : .portrait
                var args =
                    [
                        "-plRoute", shot.route, "-plSilentAudio", "-smallestTextSize", "14", "-myPart", "Chords", "-diagramInstrument",
                        shot.instrument,
                    ]
                    + run.arguments(dark: shot.dark, variant: variant) + shot.extra
                if !shot.state.isEmpty { args += ["-plState", shot.state] }
                if shot.imports { args += ["-plImport", importFiles] + (shot.save ? ["-plImportSave"] : []) }
                var arguments: [String] = args
                let landmark: (XCUIApplication) -> XCUIElement = { app in
                    switch shot.route {
                    case "library": app.buttons["Add song"]
                    case "combine": app.buttons["Save"]
                    case "import": app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save'")).firstMatch
                    default: app.buttons["Display"]
                    }
                }
                guard let app = launchForPicture(landmark, launch: { launch(LaunchScenario(arguments: arguments, freshRoot: true)) }) else {
                    continue
                }
                for tap in [shot.tap, shot.tap2, shot.tap3].compactMap({ $0 }) {
                    let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tap)).firstMatch
                    _ = button.waitForExistence(timeout: 5)
                    // A tap while the sheet is still sliding in is dropped (seen on iPad), so wait until the button can be hit.
                    for _ in 0..<20 where !button.isHittable { Thread.sleep(forTimeInterval: 0.25) }
                    button.tap()
                }
                Thread.sleep(forTimeInterval: shot.delay)
                try run.take(self, name: shot.name, harness: "chart", legacyName: "\(isPad ? "ipad" : "iphone")-\(shot.name)", variant: variant)
                app.terminate()
            }
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
