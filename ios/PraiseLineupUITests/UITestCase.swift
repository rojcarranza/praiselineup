import XCTest

/// Intent (issue #81's goal): a crash of the app on another simulator of the same Mac no longer fails a UI test, and a crash on the test's
/// own simulator still does.
///
/// XCTest fails a UI test with "Critical process PraiseLineup crashed in …" when the Mac's crash reporter tells it that a process of
/// the app's name crashed and this test is not tracking that process. The crash reporter tells it of a crash on any simulator of the Mac,
/// so the app aborting on another simulator (as it does when the Mac's audio output stalls, see ios/README.md) failed this simulator's
/// test while its own app ran on. Every UI test case derives from `UITestCase`, which records such a crash as a warning when it was on
/// another simulator, and leaves it a failure otherwise:
/// - The Mac's crash reports since the test started name the simulator each crash was on: one from this simulator keeps the failure,
///   and reports only from other simulators make it a warning naming them.
/// - The Mac stops saving an app's crash reports once it holds its limit of them, so a crash can leave no report. Then a copy of the
///   app still running on this simulator shows the crash was elsewhere, since a simulator runs one copy of an app.
/// A crash of the app this test launched is reported differently ("com.rojcarranza.praiselineup crashed") and is never touched.
///
/// Intent (the nightly run's goal that its UI suites pass, or name each failure's cause): XCTest says "Critical process testmanagerd
/// crashed" the same way, for the simulator's test service, and a busy Mac's simulators crash it many times a night. Its report names no
/// simulator in its `procPath` (the program lies in the simulator runtime, not in a simulator's folder), only in its `coalitionName`, so
/// that is read too. And the simulator starts testmanagerd again after it crashes, so a copy running here shows no crash here only when
/// it has run since before the test started.
@MainActor
class UITestCase: XCTestCase {
    nonisolated override func record(_ issue: XCTIssue) {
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
    /// `start` came from another simulator, or when there is none and the copy of <name> running on this simulator shows it did not crash
    /// here: an app's copy, or a copy of one of the simulator's own services that has run since before the test started. It stays a
    /// failure, naming what was found, when a report came from this simulator, or there is none and no copy here shows that. Every other
    /// issue is returned as it is.
    func issue(for issue: XCTIssue, since start: Date?) -> XCTIssue {
        guard issue.isFailure, let start, let simulator, let process = Self.crashedProcess(issue.compactDescription) else { return issue }
        let since = start.addingTimeInterval(-Self.margin)
        let found = reports(of: process, since: since)
        var recorded = issue
        if let own = found.first(where: { $0.simulator == simulator }) {
            recorded.compactDescription += ". Its crash report \(own.file) is from this simulator"
        } else if !found.isEmpty {
            recorded.severity = .warning
            let elsewhere = found.map { "\($0.file) from \(name(of: $0.simulator))" }.joined(separator: ", ")
            let account = found.count == 1 ? "its crash report came from another simulator"
                : "the \(found.count) crash reports since the test started came from other simulators"
            recorded.compactDescription += ". Not this test's failure: \(account) (\(elsewhere))"
        } else if let copy = running(process) {
            let noReport = "The Mac saved no crash report of it since the test started"
            if copy.app {
                recorded.severity = .warning
                recorded.compactDescription += ". Not this test's failure: \(process) still runs on this simulator (pid \(copy.pid)), "
                    + "and a simulator runs one copy of an app, so it crashed on another simulator. \(noReport)"
            } else if copy.started < since {
                recorded.severity = .warning
                recorded.compactDescription += ". Not this test's failure: \(process) has run on this simulator since "
                    + "\(Self.text(copy.started)) (pid \(copy.pid)), before the test started, so it did not crash here. \(noReport)"
            } else {
                recorded.compactDescription += ". No crash report of \(process) since the test started is in \(folder.path), and the "
                    + "\(process) running on this simulator (pid \(copy.pid)) started at \(Self.text(copy.started)), after the test "
                    + "started, as it does when the simulator starts it again after a crash"
            }
        } else {
            recorded.compactDescription += ". No crash report of \(process) since the test started is in \(folder.path), and \(process) "
                + "is not running on this simulator"
        }
        return recorded
    }

    /// A copy of a process running on this simulator.
    struct Copy {
        let pid: pid_t
        let started: Date
        /// True for an app's copy, whose program lies in this simulator's folder. False for a copy of one of the simulator's own
        /// services, such as testmanagerd, whose program lies in the simulator runtime and whose parent is this simulator's launchd_sim.
        let app: Bool
    }

    /// The copy of `process` running on this simulator: a process whose program is named `process` and lies in this simulator's folder,
    /// or whose parent is this simulator's launchd_sim. A simulator's processes are the Mac's own, so the kernel lists every simulator's
    /// processes to each of them.
    func running(_ process: String) -> Copy? {
        guard let simulator else { return nil }
        let folder = "/Devices/\(simulator)/"
        let processes = Self.processes()
        // A simulator's launchd_sim is started with its bootstrap file, which lies in the simulator's folder.
        let launchd = processes.filter { Self.command(of: $0) == "launchd_sim" }.map(\.kp_proc.p_pid)
            .first { Self.arguments(of: $0).contains { $0.contains(folder) } }
        // The kernel keeps a name's first 16 bytes, so "PraiseLineupUITests-Runner" is listed as "PraiseLineup" too: the
        // program's path tells them apart.
        let listedName = String(decoding: process.utf8.prefix(Int(MAXCOMLEN)), as: UTF8.self)
        for listed in processes where Self.command(of: listed) == listedName {
            guard let program = Self.arguments(of: listed.kp_proc.p_pid).first, program.hasSuffix("/" + process) else { continue }
            let app = program.contains(folder)
            guard app || (launchd != nil && listed.kp_eproc.e_ppid == launchd) else { continue }
            let started = listed.kp_proc.p_un.__p_starttime
            return Copy(pid: listed.kp_proc.p_pid, started: Date(timeIntervalSince1970: TimeInterval(started.tv_sec)
                + TimeInterval(started.tv_usec) / 1_000_000), app: app)
        }
        return nil
    }

    /// Every process the kernel lists.
    static func processes() -> [kinfo_proc] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return [] }
        // Room for processes started between the two calls.
        var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 64)
        size = processes.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 3, &processes, &size, nil, 0) == 0 else { return [] }
        return Array(processes.prefix(size / MemoryLayout<kinfo_proc>.stride))
    }

    /// The name the kernel lists a process by.
    static func command(of process: kinfo_proc) -> String {
        withUnsafeBytes(of: process.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// The path of the program process `pid` runs, then its arguments, read from the kernel's copy of them: their count, the path, the
    /// padding after it, then each argument. Empty when the kernel does not give them.
    static func arguments(of pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_ARGMAX]
        var argumentsMax: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctl(&mib, 2, &argumentsMax, &size, nil, 0) == 0 else { return [] }
        var arguments = [UInt8](repeating: 0, count: Int(argumentsMax))
        mib = [CTL_KERN, KERN_PROCARGS2, pid]
        size = arguments.count
        guard sysctl(&mib, 3, &arguments, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        let count = arguments.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        var rest = arguments[MemoryLayout<Int32>.size..<size]
        let program = String(decoding: rest.prefix { $0 != 0 }, as: UTF8.self)
        rest = rest.drop { $0 != 0 }.drop { $0 == 0 }
        var listed = [program]
        while listed.count <= count, !rest.isEmpty {
            listed.append(String(decoding: rest.prefix { $0 != 0 }, as: UTF8.self))
            rest = rest.drop { $0 != 0 }.dropFirst()
        }
        return listed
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

    /// Reads a report: a line of JSON naming the app, then the report itself as JSON. Its `procPath` holds the simulator's id for an app
    /// that ran on one (`…/CoreSimulator/Devices/<id>/data/…`). A service of the simulator runtime, such as testmanagerd, runs from the
    /// runtime (`/Volumes/VOLUME/*/testmanagerd`), so for it the id is read from its `coalitionName`
    /// (`com.apple.CoreSimulator.SimDevice.<id>`).
    static func report(_ url: URL) -> Report? {
        guard let text = try? String(contentsOf: url, encoding: .utf8), let lineEnd = text.firstIndex(of: "\n"),
              let body = try? JSONSerialization.jsonObject(with: Data(text[text.index(after: lineEnd)...].utf8)) as? [String: Any],
              let process = body["procName"] as? String, let caught = body["captureTime"] as? String, let time = date(caught) else { return nil }
        let path = body["procPath"] as? String ?? ""
        let coalition = body["coalitionName"] as? String ?? ""
        let simulator = (path.firstMatch(of: #/\/CoreSimulator\/Devices\/([0-9A-F-]{36})\//#)
            ?? coalition.firstMatch(of: #/^com\.apple\.CoreSimulator\.SimDevice\.([0-9A-F-]{36})$/#)).map { String($0.1) }
        return Report(file: url.lastPathComponent, process: process, simulator: simulator, time: time)
    }

    /// Reads a report's "2026-11-07 19:33:42.6838 +0100", to the second.
    static func date(_ text: String) -> Date? {
        formatter.date(from: text.replacing(#/\.\d+/#, with: ""))
    }

    /// Writes a time as a report does, to the second: "2026-11-07 19:33:42 +0100".
    static func text(_ date: Date) -> String {
        formatter.string(from: date)
    }

    private static var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter
    }

    /// A simulator as Xcode names it, with its id: "PL-1234abcd iPhone 18 Pro (<id>)". A simulator deleted since has only its id.
    func name(of simulator: String?) -> String {
        guard let simulator else { return "the Mac itself" }
        let plist = simulators.appendingPathComponent(simulator).appendingPathComponent("device.plist")
        guard let data = try? Data(contentsOf: plist),
              let device = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let name = device["name"] as? String else { return "simulator \(simulator), since deleted" }
        return "\(name) (\(simulator))"
    }
}
