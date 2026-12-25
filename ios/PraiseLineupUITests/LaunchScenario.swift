import XCTest

/// The one way a UI test starts the app: `UITestCase.launch(_:)` (PLS-1234's UI-launch part).
///
/// - Data: each test has a data root of its own (`-plDataRoot <id>`, `DataRoot` in the app): its own UserDefaults suite and folder, empty at
///   the test's first launch, so no choice, song or session an earlier test left on the simulator reaches it, whatever the app keeps there
///   later. A later launch in the same test names the same id and meets what the first one kept; `freshRoot` starts an empty one instead.
/// - Server: none. The app reaches no server unless the scenario names one (`server`), so a test never uses the shared test server, which
///   holds the church's songs, by leaving something out.
/// - Date: pinned by the app to Wednesday 11 November 2026 (`PLClock`), unless the scenario signs in to a server.
struct LaunchScenario {
    /// `-plRoute`: the screen to start on.
    var route: String?
    /// `-plState`: what to set up on it (`LaunchState`).
    var state: String?
    /// The server to sign in to and sync with, as `-plServer`; nil starts with none.
    var server: URL?
    /// Starts on an empty root even though this test launched before.
    var freshRoot = false
    /// Every other launch argument, such as `-myPart`, `-appearance` or `-plSilentAudio`.
    var arguments: [String] = []

    init(
        route: String? = nil, state: String? = nil, server: URL? = nil, arguments: [String] = [], freshRoot: Bool = false
    ) {
        self.route = route
        self.state = state.flatMap { $0.isEmpty ? nil : $0 }
        self.server = server
        self.freshRoot = freshRoot
        self.arguments = arguments
    }

    /// The launch arguments of this scenario for the data root `root`.
    func launchArguments(root: String) -> [String] {
        var all = ["-plDataRoot", root]
        if let route { all += ["-plRoute", route] }
        if let state { all += ["-plState", state] }
        if let server { all += ["-plServer", server.absoluteString] }
        return all + arguments
    }
}

extension UITestCase {
    /// Starts the app the way `scenario` says and returns it. The only place a test case starts the app.
    @discardableResult func launch(_ scenario: LaunchScenario) -> XCUIApplication {
        let app = prepared(scenario)
        start(app)
        return app
    }

    /// Launches a prepared `app`, or launches it again, and ends the test at once when the app that came up runs without the launch's
    /// settings: iOS can open the app by itself just before the test does, and every later step would then fail for a reason that names
    /// nothing (issue #1297).
    func start(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.launch()
        guard let flag = app.launchArguments.firstIndex(of: "-plDataRoot") else { return }
        let root = app.launchArguments[flag + 1]
        let readout = app.descendants(matching: .any)["pl-idle"].firstMatch
        let shown = readout.waitForExistence(timeout: 30) ? readout.label : nil
        guard shown?.contains(" root=\(root) ") != true else { return }
        continueAfterFailure = false
        XCTFail(
            "the app is running without this test's launch settings: pl-idle \(shown.map { "reads \"\($0)\"" } ?? "is not on the screen"), "
                + "and the launch named root=\(root). Something else opened the app, such as a Live Activity an earlier run left.",
            file: file, line: line)
    }

    /// The app with `scenario`'s arguments, not yet launched: for a test that measures its launch, or launches it again itself. Each
    /// `launch()` of it meets the data root it was prepared with.
    func prepared(_ scenario: LaunchScenario) -> XCUIApplication {
        if scenario.freshRoot { startNewDataRoot() }
        let app = XCUIApplication()
        app.launchArguments = scenario.launchArguments(root: dataRoot)
        return app
    }

    /// Launches a prepared `app` on a data root no earlier launch used. A `measure` block that launches one app five times calls it, so
    /// each measured launch starts on an empty store as a reset launch did, not on what the one before saved.
    func launchOnFreshDataRoot(_ app: XCUIApplication) {
        startNewDataRoot()
        if let flag = app.launchArguments.firstIndex(of: "-plDataRoot") { app.launchArguments[flag + 1] = dataRoot }
        start(app)
    }
}

extension XCUIApplication {
    /// The sync rounds that have ended since launch, as the app counts them in `pl-idle`; nil when it shows no such element.
    var syncRounds: Int? { idleReadout.flatMap { Self.rounds(inReadout: $0) } }

    /// What `pl-idle` says: "idle rounds=3", or "busy saves=1 sync rounds=3" while changes, a round or an import are still going.
    var idleReadout: String? {
        let element = descendants(matching: .any)["pl-idle"].firstMatch
        return element.exists ? element.label : nil
    }

    /// Waits until the app has nothing still on its way: no change waiting to reach the server, no sync round, no song file being read.
    /// Use it where a test would sleep for the longest the work could take.
    @discardableResult
    func waitUntilIdle(timeout: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        var last = idleReadout
        while Date() < deadline {
            last = idleReadout
            // Idle on two readings in a row, a second apart: a change made a moment ago queues its round after the pause that batches edits.
            if last?.hasPrefix("idle") == true {
                RunLoop.current.run(until: Date().addingTimeInterval(1))
                if idleReadout?.hasPrefix("idle") == true { return true }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail("the app was still busy after \(Int(timeout)) s (pl-idle: \(last ?? "missing"))", file: file, line: line)
        return false
    }

    /// Waits until the app is idle, then for a sync round that starts after that and ends: the round the app's own loop runs every
    /// 30 seconds, or the one a change starts. A round already running at the call is not counted, since what a test checks after it
    /// may have been read before the test's own change landed. Returns false when none ended within `timeout`.
    @discardableResult
    func waitForSyncRound(timeout: TimeInterval = 75, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        guard waitUntilIdle(file: file, line: line) else { return false }
        guard let before = syncRounds else {
            XCTFail("the app shows no pl-idle element", file: file, line: line)
            return false
        }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let now = syncRounds, now > before { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail("no sync round ended within \(Int(timeout)) s (pl-idle: \(idleReadout ?? "missing"))", file: file, line: line)
        return false
    }

    private static func rounds(inReadout readout: String) -> Int? {
        readout.firstMatch(of: #/(?:^| )rounds=(\d+)$/#).flatMap { Int($0.1) }
    }
}
