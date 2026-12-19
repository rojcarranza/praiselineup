import XCTest

/// Intent (issue #81's goal): a crash of the app on another simulator of the same Mac no longer fails a UI test, and a crash on the test's
/// own simulator still does. `UITestCase` decides from the Mac's crash reports, and when there is none, from the processes running on this
/// simulator. These tests give it two real reports, cut to the fields it reads: the app aborting on an iPad simulator while an audit test
/// ran on an iPhone simulator (the failure behind issue #81), and the app aborting earlier on a gate run's own simulator. For the running
/// processes they read the Mac's own, with this test runner standing in for the app.
///
/// Intent (issue #1020's goal): a test that ended its own app has no copy of it running, so for a crash with no report `UITestCase` reads
/// how the app ended in this simulator's log. One test launches the app, ends it as a test does and reads the real log; another gives it
/// real lines of the app aborting on a simulator after it was ended there, cut to the fields read.
///
/// The same holds for testmanagerd, the simulator's test service, whose crashes failed UI tests in the nightly run: one real report of it
/// crashing on the nightly run's own iPhone simulator, which names that simulator only in its coalition, and the copy of it this test's
/// own simulator runs, for when there is no report.
final class CrashReportsTests: UITestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("CrashReportFixtures")
    /// The iPad simulator whose app aborted while the audit test ran (PraiseLineup-2026-11-07-193345.ips).
    private static let iPad = "B00DC476-FAF9-4F38-9A8E-46AF2A28B13B"
    /// The gate run's simulator whose app aborted before the audit test started (PraiseLineup-2026-11-07-192514.ips).
    private static let gateRun = "F7082CDA-C0EF-4A4F-8E42-EEECFC8D63AC"
    /// The nightly run's iPhone simulator, whose testmanagerd crashed while its UI suites ran (testmanagerd-2026-11-19-045428.ips).
    private static let nightlyPhone = "D3750221-0399-4F44-BB7A-510B9345F78E"
    /// The failure XCTest recorded in the audit test, in its own words.
    private let crash = XCTIssue(type: .system, compactDescription: "Critical process PraiseLineup crashed in (null)")
    /// The failure XCTest recorded in the nightly run's UI tests for testmanagerd, in its own words.
    private let serviceCrash = XCTIssue(type: .system, compactDescription: "Critical process testmanagerd crashed in (null)")

    /// A reading of this simulator's log that names no app's end.
    private static let quietLog: @Sendable (Date) -> String? = { _ in "" }
    /// A reports folder with no reports in it, as when the Mac saved none.
    private static let noReports = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("no crash reports")

    /// The Mac's reports as this simulator reads them, from a folder holding none, with `log` as this simulator's log.
    private func noReportsHere(log: @escaping @Sendable (Date) -> String?) -> CrashReports {
        CrashReports(folder: Self.noReports, simulators: CrashReports.onThisMac.simulators, simulator: CrashReports.onThisMac.simulator, log: log)
    }

    private func reports(on simulator: String, log: @escaping @Sendable (Date) -> String? = quietLog) -> CrashReports {
        CrashReports(folder: Self.fixtures, simulators: Self.fixtures, simulator: simulator, log: log)
    }

    private func at(_ time: String) throws -> Date {
        try XCTUnwrap(CrashReports.date(time))
    }

    func testACrashOnAnotherSimulatorIsAWarningThatNamesIt() throws {
        let issue = reports(on: Self.gateRun).issue(for: crash, since: try at("2026-11-07 19:33:30 +0100"))
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.hasSuffix(
                "came from another simulator (PraiseLineup-2026-11-07-193345.ips from "
                    + "simulator \(Self.iPad), since deleted)"), issue.compactDescription)
    }

    func testACrashOnThisSimulatorStaysAFailure() throws {
        let issue = reports(on: Self.iPad).issue(for: crash, since: try at("2026-11-07 19:33:30 +0100"))
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(
            issue.compactDescription.hasSuffix("Its crash report PraiseLineup-2026-11-07-193345.ips is from this simulator"),
            issue.compactDescription)
    }

    /// The other simulator's report is from before the test started, so it cannot explain this crash.
    func testACrashWithNoReportSinceTheTestStartedStaysAFailure() throws {
        let issue = reports(on: Self.gateRun).issue(for: crash, since: try at("2026-11-07 19:34:00 +0100"))
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(issue.compactDescription.contains("No crash report of PraiseLineup since the test started"), issue.compactDescription)
    }

    /// The Mac saves no crash report once it holds its limit of an app's reports, so a crash can leave none. The test runner stands in
    /// for the app: it runs on this simulator, so a crash of a process of its name must have been on another one.
    func testACrashWithNoReportOfAProcessStillRunningHereIsAWarning() throws {
        let here = reports(on: try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"]))
        let runner = try XCTUnwrap(Bundle.main.executableURL?.lastPathComponent)
        let issue = here.issue(for: XCTIssue(type: .system, compactDescription: "Critical process \(runner) crashed in (null)"), since: Date())
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.contains("\(runner) still runs on this simulator (pid \(getpid()))"), issue.compactDescription)
    }

    /// The same process seen from a simulator it does not run on: no report and no copy running there, so the failure stands.
    func testACrashWithNoReportOfAProcessRunningOnlyElsewhereStaysAFailure() throws {
        let runner = try XCTUnwrap(Bundle.main.executableURL?.lastPathComponent)
        let issue = reports(on: Self.iPad).issue(
            for: XCTIssue(type: .system, compactDescription: "Critical process \(runner) crashed in (null)"),
            since: Date())
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(issue.compactDescription.hasSuffix("and \(runner) is not running on this simulator"), issue.compactDescription)
    }

    /// The test ended its app, so no copy of it runs here, and the Mac saved no report: this simulator's log shows the app ended here only
    /// on request, so the crash was elsewhere.
    func testACrashWithNoReportAfterTheTestEndedItsAppIsAWarning() throws {
        let start = Date()
        let app = XCUIApplication()
        app.launchArguments = ["-plRoute", "song-grace", "-plResetStore", "-plSilentAudio"]
        app.launch()
        app.terminate()
        let issue = noReportsHere(log: CrashReports.simulatorLog).issue(for: crash, since: start)
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.contains("this simulator's log shows it ended here since the test started only on request"),
            issue.compactDescription)
    }

    /// The app was ended on request, then started again and aborted, here: the failure stands, naming how it ended.
    func testACrashWithNoReportOfAnAppThatAbortedHereStaysAFailure() throws {
        XCUIApplication().terminate()
        let log = try String(contentsOf: Self.fixtures.appendingPathComponent("springboard-app-ends.ndjson"), encoding: .utf8)
        let issue = noReportsHere(log: { _ in log }).issue(for: crash, since: try at("2026-12-05 13:21:40 +0100"))
        XCTAssertTrue(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.contains("this simulator's log shows how com.rojcarranza.praiselineup ended here (pid 76643 at "),
            issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.contains(": domain:frontboard(10) code:force-quit(0xfbfbfbfb), pid 76844 at "),
            issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.contains(": domain:signal(2) code:SIGABRT(6))"), issue.compactDescription)
    }

    /// testmanagerd runs from the simulator runtime, so its report names the simulator only in its coalition.
    func testATestmanagerdCrashOnThisSimulatorStaysAFailure() throws {
        let issue = reports(on: Self.nightlyPhone).issue(for: serviceCrash, since: try at("2026-11-19 04:54:20 +0100"))
        XCTAssertTrue(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.hasSuffix("Its crash report testmanagerd-2026-11-19-045428.ips is from this simulator"),
            issue.compactDescription)
    }

    /// With no report, the testmanagerd this test's own simulator runs shows no crash here when it has run since before the test
    /// started. The window opens now: this simulator's testmanagerd has served this test runner since earlier.
    func testATestmanagerdCrashWithNoReportWhileThisSimulatorsCopyRunsOnIsAWarning() throws {
        let here = reports(on: try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"]))
        let issue = here.issue(for: serviceCrash, since: Date().addingTimeInterval(CrashReports.margin))
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.contains("testmanagerd has run on this simulator since"), issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.contains("before the test started, so it did not crash here"), issue.compactDescription)
    }

    /// The simulator starts testmanagerd again after it crashes, so a copy that started after the test began may be that restart: the
    /// failure stands. The test here began before this simulator's testmanagerd started.
    func testATestmanagerdCrashWithNoReportWhileThisSimulatorsCopyStartedSinceStaysAFailure() throws {
        let here = reports(on: try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"]))
        let issue = here.issue(for: serviceCrash, since: try at("2026-11-19 05:00:00 +0100"))
        XCTAssertTrue(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(
            issue.compactDescription.contains("after the test started, as it does when the simulator starts it again after a crash"),
            issue.compactDescription)
    }

    func testAnyOtherFailureIsRecordedAsItIs() throws {
        let failure = XCTIssue(type: .assertionFailure, compactDescription: "XCTAssertTrue failed - Settings did not open")
        XCTAssertEqual(reports(on: Self.gateRun).issue(for: failure, since: try at("2026-11-07 19:33:30 +0100")), failure)
    }
}
