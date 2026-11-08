import XCTest

/// Intent (issue #81's goal): a crash of the app on another simulator of the same Mac no longer fails a UI test, and a crash on the test's
/// own simulator still does. `UITestCase` decides from the Mac's crash reports, and when there is none, from the processes running on this
/// simulator. These tests give it two real reports, cut to the fields it reads: the app aborting on an iPad simulator while an audit test
/// ran on an iPhone simulator (the failure behind issue #81), and the app aborting earlier on a gate run's own simulator. For the running
/// processes they read the Mac's own, with this test runner standing in for the app. No app is launched.
final class CrashReportsTests: UITestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("CrashReportFixtures")
    /// The iPad simulator whose app aborted while the audit test ran (PraiseEverywhere-2026-11-07-193345.ips).
    private static let iPad = "B00DC476-FAF9-4F38-9A8E-46AF2A28B13B"
    /// The gate run's simulator whose app aborted before the audit test started (PraiseEverywhere-2026-11-07-192514.ips).
    private static let gateRun = "F7082CDA-C0EF-4A4F-8E42-EEECFC8D63AC"
    /// The failure XCTest recorded in the audit test, in its own words.
    private let crash = XCTIssue(type: .system, compactDescription: "Critical process PraiseEverywhere crashed in (null)")

    private func reports(on simulator: String) -> CrashReports {
        CrashReports(folder: Self.fixtures, simulators: Self.fixtures, simulator: simulator)
    }

    private func at(_ time: String) throws -> Date {
        try XCTUnwrap(CrashReports.date(time))
    }

    func testACrashOnAnotherSimulatorIsAWarningThatNamesIt() throws {
        let issue = reports(on: Self.gateRun).issue(for: crash, since: try at("2026-11-07 19:33:30 +0100"))
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.hasSuffix("came from another simulator (PraiseEverywhere-2026-11-07-193345.ips from "
            + "simulator \(Self.iPad), since deleted)"), issue.compactDescription)
    }

    func testACrashOnThisSimulatorStaysAFailure() throws {
        let issue = reports(on: Self.iPad).issue(for: crash, since: try at("2026-11-07 19:33:30 +0100"))
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(issue.compactDescription.hasSuffix("Its crash report PraiseEverywhere-2026-11-07-193345.ips is from this simulator"),
                      issue.compactDescription)
    }

    /// The other simulator's report is from before the test started, so it cannot explain this crash.
    func testACrashWithNoReportSinceTheTestStartedStaysAFailure() throws {
        let issue = reports(on: Self.gateRun).issue(for: crash, since: try at("2026-11-07 19:34:00 +0100"))
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(issue.compactDescription.contains("No crash report of PraiseEverywhere since the test started"), issue.compactDescription)
    }

    /// The Mac saves no crash report once it holds its limit of an app's reports, so a crash can leave none. The test runner stands in
    /// for the app: it runs on this simulator, so a crash of a process of its name must have been on another one.
    func testACrashWithNoReportOfAProcessStillRunningHereIsAWarning() throws {
        let here = CrashReports(folder: Self.fixtures, simulators: Self.fixtures,
                                simulator: try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"]))
        let runner = try XCTUnwrap(Bundle.main.executableURL?.lastPathComponent)
        let issue = here.issue(for: XCTIssue(type: .system, compactDescription: "Critical process \(runner) crashed in (null)"), since: Date())
        XCTAssertFalse(issue.isFailure, issue.compactDescription)
        XCTAssertTrue(issue.compactDescription.contains("\(runner) still runs on this simulator (pid \(getpid()))"), issue.compactDescription)
    }

    /// The same process seen from a simulator it does not run on: no report and no copy running there, so the failure stands.
    func testACrashWithNoReportOfAProcessRunningOnlyElsewhereStaysAFailure() throws {
        let runner = try XCTUnwrap(Bundle.main.executableURL?.lastPathComponent)
        let issue = reports(on: Self.iPad).issue(for: XCTIssue(type: .system, compactDescription: "Critical process \(runner) crashed in (null)"),
                                                 since: Date())
        XCTAssertTrue(issue.isFailure)
        XCTAssertTrue(issue.compactDescription.hasSuffix("and \(runner) is not running on this simulator"), issue.compactDescription)
    }

    func testAnyOtherFailureIsRecordedAsItIs() throws {
        let failure = XCTIssue(type: .assertionFailure, compactDescription: "XCTAssertTrue failed - Settings did not open")
        XCTAssertEqual(reports(on: Self.gateRun).issue(for: failure, since: try at("2026-11-07 19:33:30 +0100")), failure)
    }
}
