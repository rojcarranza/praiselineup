import XCTest

/// Intent (issue #81's goal): a crash of the app on another simulator of the same Mac no longer fails a UI test, and a crash on the test's
/// own simulator still does.
///
/// XCTest fails a UI test with "Critical process PraiseEverywhere crashed in …" when Xcode hands it a crash report for the app's process
/// name whose process this test is not tracking. Xcode finds those reports by process name alone, in the Mac's own crash report folder,
/// where every simulator's crashes land, so the app aborting on another simulator (as it does when the Mac's audio output stalls, see
/// ios/README.md) failed this simulator's test while its own app ran on. Every UI test case derives from `UITestCase`, which reads the
/// reports written since the test started: when each of them came from another simulator, the crash is recorded as a warning naming that
/// simulator. A report from this simulator, or none at all, leaves it a failure. A crash of the app this test launched is reported
/// differently ("PraiseEverywhere crashed in …") and is never touched.
class UITestCase: XCTestCase {
    override func record(_ issue: XCTIssue) {
        super.record(CrashReports.onThisMac.issue(for: issue, since: testRun?.startDate))
    }
}

/// Fails a UI test case that does not derive from `UITestCase`, so no new suite misses the check above. `PasteboardLinkCheck`, the
/// bundle's principal class, adds it.
final class UITestCaseCheck: NSObject, XCTestObservation {
    func testCaseWillStart(_ testCase: XCTestCase) {
        guard !(testCase is UITestCase) else { return }
        testCase.record(XCTIssue(type: .system, compactDescription: "\(type(of: testCase)) derives from XCTestCase: make it a UITestCase "
            + "(UITestCase.swift), so a crash of the app on another simulator does not fail it."))
    }
}

/// The Mac's crash reports, as a test runner on one of its simulators reads them.
struct CrashReports {
    /// The folder the Mac writes every process's crash reports to, the apps on its simulators included.
    let folder: URL
    /// The folder holding one folder for each simulator, named by its id.
    let simulators: URL
    /// The id of the simulator this test runs on.
    let simulator: String?

    static let onThisMac: CrashReports = {
        let environment = ProcessInfo.processInfo.environment
        let home = URL(fileURLWithPath: environment["SIMULATOR_HOST_HOME"] ?? NSHomeDirectory())
        return CrashReports(folder: home.appendingPathComponent("Library/Logs/DiagnosticReports"),
                            simulators: home.appendingPathComponent("Library/Developer/CoreSimulator/Devices"),
                            simulator: environment["SIMULATOR_UDID"])
    }()

    /// How long before the test's start a crash still counts. XCTest starts watching for crashes as the test begins, and a report is
    /// dated when its crash was caught, a few seconds before it is written.
    static let margin: TimeInterval = 10

    /// One crash report: which process crashed, on which simulator, and when.
    struct Report {
        let file: String
        let process: String
        /// The id of the simulator the process ran on; nil for a process that ran on the Mac itself.
        let simulator: String?
        let time: Date
    }

    /// The issue to record for `issue`. A "Critical process <name> crashed" failure becomes a warning when every report of <name> since
    /// `start` came from another simulator; it stays a failure, naming its report, when one came from this simulator or none was found.
    /// Every other issue is returned as it is.
    func issue(for issue: XCTIssue, since start: Date?) -> XCTIssue {
        guard issue.isFailure, let start, let simulator, let process = Self.crashedProcess(issue.compactDescription) else { return issue }
        let found = reports(of: process, since: start.addingTimeInterval(-Self.margin))
        var recorded = issue
        if found.isEmpty {
            recorded.compactDescription += ". No crash report of \(process) since the test started is in \(folder.path)"
        } else if let own = found.first(where: { $0.simulator == simulator }) {
            recorded.compactDescription += ". Its crash report \(own.file) is from this simulator"
        } else {
            recorded.severity = .warning
            let elsewhere = found.map { "\($0.file) from \(name(of: $0.simulator))" }.joined(separator: ", ")
            let account = found.count == 1 ? "its crash report came from another simulator"
                : "the \(found.count) crash reports since the test started came from other simulators"
            recorded.compactDescription += ". Not this test's failure: \(account) (\(elsewhere))"
        }
        return recorded
    }

    /// The process a "Critical process <name> crashed in <symbol>" failure names.
    static func crashedProcess(_ description: String) -> String? {
        description.firstMatch(of: #/^Critical process (.+?) crashed( in |$)/#).map { String($0.1) }
    }

    /// The reports of `process` whose crash was caught at `start` or later, oldest first.
    func reports(of process: String, since start: Date) -> [Report] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files
            .filter { $0.lastPathComponent.hasPrefix(process + "-") && $0.pathExtension == "ips" }
            // A report is written after its crash, so a file last written before `start` holds an older crash.
            .filter { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) >= start }
            .compactMap(Self.report)
            .filter { $0.process == process && $0.time >= start }
            .sorted { $0.time < $1.time }
    }

    /// Reads a report: a line of JSON naming the app, then the report itself as JSON. Its `procPath` holds the simulator's id for a
    /// process that ran on one (`…/CoreSimulator/Devices/<id>/data/…`).
    static func report(_ url: URL) -> Report? {
        guard let text = try? String(contentsOf: url, encoding: .utf8), let lineEnd = text.firstIndex(of: "\n"),
              let body = try? JSONSerialization.jsonObject(with: Data(text[text.index(after: lineEnd)...].utf8)) as? [String: Any],
              let process = body["procName"] as? String, let caught = body["captureTime"] as? String, let time = date(caught) else { return nil }
        let path = body["procPath"] as? String ?? ""
        let simulator = path.firstMatch(of: #/\/CoreSimulator\/Devices\/([0-9A-F-]{36})\//#).map { String($0.1) }
        return Report(file: url.lastPathComponent, process: process, simulator: simulator, time: time)
    }

    /// Reads a report's "2026-11-07 19:33:42.6838 +0100", to the second.
    static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter.date(from: text.replacing(#/\.\d+/#, with: ""))
    }

    /// A simulator as Xcode names it, with its id: "PE-1234abcd iPhone 18 Pro (<id>)". A simulator deleted since has only its id.
    func name(of simulator: String?) -> String {
        guard let simulator else { return "the Mac itself" }
        let plist = simulators.appendingPathComponent(simulator).appendingPathComponent("device.plist")
        guard let data = try? Data(contentsOf: plist),
              let device = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let name = device["name"] as? String else { return "simulator \(simulator), since deleted" }
        return "\(name) (\(simulator))"
    }
}
