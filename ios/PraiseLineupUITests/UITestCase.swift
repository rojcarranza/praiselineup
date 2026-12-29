import XCTest
import os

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
/// - Intent (issue #1020's goal): a test that ended its own app with `app.terminate()` leaves no copy running, so XCTest's notice of a
///   crash elsewhere, which often reaches the test while it ends its app, failed it. With no report and no copy, this simulator's own
///   log, which says how each app here ended, shows the app ended here only on request, so the crash was elsewhere.
/// A crash of the app this test launched is reported differently ("com.rojcarranza.praiselineup crashed") and is never touched.
///
/// Intent (the nightly run's goal that its UI suites pass, or name each failure's cause): XCTest says "Critical process testmanagerd
/// crashed" the same way, for the simulator's test service, and a busy Mac's simulators crash it many times a night. Its report names no
/// simulator in its `procPath` (the program lies in the simulator runtime, not in a simulator's folder), only in its `coalitionName`, so
/// that is read too. And the simulator starts testmanagerd again after it crashes, so a copy running here shows no crash here only when
/// it has run since before the test started.
@MainActor
class UITestCase: XCTestCase {
    /// The id of this test's data root (`LaunchScenario`): one for the whole test, so a relaunch keeps what the first launch saved.
    private(set) var dataRoot = UUID().uuidString

    func startNewDataRoot() { dataRoot = UUID().uuidString }

    /// Opens the root an earlier test run made, for a journey whose phases are separate runs on one simulator (`TwoDeviceJourney`).
    func resumeDataRoot(_ id: String) { dataRoot = id }

    nonisolated override func record(_ issue: XCTIssue) {
        super.record(CrashReports.onThisMac.issue(for: issue, since: testRun?.startDate))
    }
}

/// Walking the libraries-first Library (PLS-765), which every test that used to read the flat list goes through.
extension XCUIApplication {
    /// Opens one library, by the id Library gives it: "Mine", "Starter" (the Songbook) or a group's id. It works from Library's home
    /// and from a library that is open (the way back first). False when no way to it shows.
    @discardableResult func openLibrary(_ id: String, timeout: TimeInterval = 15) -> Bool {
        let any = descendants(matching: .any)
        let row = any["library-\(id)"].firstMatch
        let back = buttons["library-back"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if row.appears(within: 1) {
                row.tap()
                return true
            }
            if back.exists { back.tap() }
        }
        return false
    }

    /// Opens Combine songs' First song sheet from the page's plus, for a song added to the group picked under Add to, or else to the library that
    /// is open, or to Mine on Library's home.
    func openFirstSongOfCombine(addingTo group: String? = nil) {
        for step in ["Add song"] + (group.map { ["add-to-\($0)"] } ?? []) + ["add-song-create", "add-song-combine"] {
            let button = buttons[step].firstMatch
            XCTAssertTrue(button.appears(within: 10), "no \(step) on the way to Combine songs")
            for _ in 0..<4 where !button.isHittable { swipeUp() }
            button.tap()
        }
        // Tapped without a swipe: it stands at the top of a page that is still coming in, where a swipe would scroll it away.
        let first = buttons["First song"].firstMatch
        XCTAssertTrue(first.appears(within: 10), "Combine songs did not open")
        first.tap()
        XCTAssertTrue(buttons["source-all"].appears(within: 10), "the song sheet shows no source buttons")
    }

    /// Types `text` into the open library's search once its keyboard is up, as a tap that has not yet focused the field drops the keys.
    func searchLibrary(_ text: String) {
        let field = librarySearch
        let settled = NSPredicate { _, _ in field.exists && field.isHittable }
        _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: settled, object: nil)], timeout: 10)
        for _ in 0..<4 {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if givesKeys(to: field, within: 5) { break }
        }
        field.typeText(text)
    }

    /// A section's heading on the song page's chart. The song order line above the chart names the same sections, so the heading is the
    /// first one under that line.
    func chartHeading(_ name: String) -> XCUIElement {
        let line = buttons["song-order"]
        let below = line.exists ? line.frame.maxY : 0
        let headings = staticTexts.matching(NSPredicate(format: "label ==[c] %@", name)).allElementsBoundByIndex
        return headings.first { $0.frame.minY >= below } ?? staticTexts.matching(NSPredicate(format: "label ==[c] %@", name)).firstMatch
    }

    /// The search of the library that is open: its placeholder is "Search <library>", unlike Library's home, which searches every library.
    var librarySearch: XCUIElement {
        textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Search ' AND placeholderValue != 'Search all libraries'")).firstMatch
    }
}

/// Fails a UI test case that does not derive from `UITestCase`, so no new suite misses the check above. `PasteboardLinkCheck`, the
/// bundle's principal class, adds it.
final class UITestCaseCheck: NSObject, XCTestObservation {
    func testCaseWillStart(_ testCase: XCTestCase) {
        guard !(testCase is UITestCase) else { return }
        testCase.record(
            XCTIssue(
                type: .system,
                compactDescription: "\(type(of: testCase)) derives from XCTestCase: make it a UITestCase "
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
    /// SpringBoard's lines on the apps that ended on this simulator since a time, from this simulator's own log, as
    /// `log show --style ndjson` prints them; nil when the log cannot be read.
    let log: @Sendable (Date) -> String?

    static let onThisMac: CrashReports = {
        let environment = ProcessInfo.processInfo.environment
        let home = URL(fileURLWithPath: environment["SIMULATOR_HOST_HOME"] ?? NSHomeDirectory())
        return CrashReports(
            folder: home.appendingPathComponent("Library/Logs/DiagnosticReports"),
            simulators: home.appendingPathComponent("Library/Developer/CoreSimulator/Devices"),
            simulator: environment["SIMULATOR_UDID"], log: simulatorLog)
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
    /// here: an app's copy, or a copy of one of the simulator's own services that has run since before the test started. With neither, it
    /// becomes a warning when <name> is an app installed here and this simulator's log shows it ended here since `start` only on request,
    /// as when the test ends its app. It stays a failure, naming what was found, when a report places a crash on this simulator, or when
    /// nothing places it elsewhere. Every other issue is returned as it is.
    func issue(for issue: XCTIssue, since start: Date?) -> XCTIssue {
        guard issue.isFailure, let start, let simulator, let process = Self.crashedProcess(issue.compactDescription) else { return issue }
        let since = start.addingTimeInterval(-Self.margin)
        let found = reports(of: process, since: since)
        var recorded = issue
        if let own = found.first(where: { $0.simulator == simulator }) {
            recorded.compactDescription += ". Its crash report \(own.file) is from this simulator"
            return recorded
        }
        if !found.isEmpty {
            recorded.severity = .warning
            let elsewhere = found.map { "\($0.file) from \(name(of: $0.simulator))" }.joined(separator: ", ")
            let account =
                found.count == 1
                ? "its crash report came from another simulator"
                : "the \(found.count) crash reports since the test started came from other simulators"
            recorded.compactDescription += ". Not this test's failure: \(account) (\(elsewhere))"
            return recorded
        }
        let noReport = "The Mac saved no crash report of it since the test started"
        let copy = running(process)
        if let copy, copy.app {
            recorded.severity = .warning
            recorded.compactDescription +=
                ". Not this test's failure: \(process) still runs on this simulator (pid \(copy.pid)), "
                + "and a simulator runs one copy of an app, so it crashed on another simulator. \(noReport)"
            return recorded
        }
        if let copy, copy.started < since {
            recorded.severity = .warning
            recorded.compactDescription +=
                ". Not this test's failure: \(process) has run on this simulator since "
                + "\(Self.text(copy.started)) (pid \(copy.pid)), before the test started, so it did not crash here. \(noReport)"
            return recorded
        }
        var searched = ". No crash report of \(process) since the test started is in \(folder.path)"
        // With no copy running, an app the test ended itself looks like one that crashed here; this simulator's log tells them apart.
        if copy == nil, let app = installedApp(process) {
            let ended = log(since).map { Self.ends(of: app, inLog: $0).filter { $0.time >= since } }
            if let ended, !ended.isEmpty, ended.allSatisfy(\.requested) {
                recorded.severity = .warning
                recorded.compactDescription +=
                    ". Not this test's failure: \(process) is not running on this simulator, and this simulator's log shows it ended here "
                    + "since the test started only on request (\(Self.describe(ended))), as when a test ends its app, so it crashed on "
                    + "another simulator. \(noReport)"
                return recorded
            }
            searched +=
                ended.map {
                    $0.isEmpty
                        ? ", this simulator's log shows no end of \(app) since then"
                        : ", this simulator's log shows how \(app) ended here (\(Self.describe($0)))"
                } ?? ", this simulator's log could not be read"
        }
        if let copy {
            recorded.compactDescription +=
                searched + ", and the \(process) running on this simulator (pid \(copy.pid)) started at "
                + "\(Self.text(copy.started)), after the test started, as it does when the simulator starts it again after a crash"
        } else {
            recorded.compactDescription += searched + ", and \(process) is not running on this simulator"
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
            return Copy(
                pid: listed.kp_proc.p_pid,
                started: Date(
                    timeIntervalSince1970: TimeInterval(started.tv_sec)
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
        return
            files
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
            let process = body["procName"] as? String, let caught = body["captureTime"] as? String, let time = date(caught)
        else { return nil }
        let path = body["procPath"] as? String ?? ""
        let coalition = body["coalitionName"] as? String ?? ""
        let simulator =
            (path.firstMatch(of: #/\/CoreSimulator\/Devices\/([0-9A-F-]{36})\//#)
            ?? coalition.firstMatch(of: #/^com\.apple\.CoreSimulator\.SimDevice\.([0-9A-F-]{36})$/#)).map { String($0.1) }
        return Report(file: url.lastPathComponent, process: process, simulator: simulator, time: time)
    }

    /// The bundle identifier of the app whose program is `process`, installed on this simulator; nil when no such app is installed here.
    func installedApp(_ process: String) -> String? {
        guard let simulator else { return nil }
        let apps = simulators.appendingPathComponent(simulator).appendingPathComponent("data/Containers/Bundle/Application")
        for folder in (try? FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)) ?? [] {
            let plist = folder.appendingPathComponent(process + ".app/Info.plist")
            guard let data = try? Data(contentsOf: plist),
                let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                info["CFBundleExecutable"] as? String == process, let app = info["CFBundleIdentifier"] as? String
            else { continue }
            return app
        }
        return nil
    }

    /// One end of an app on this simulator, as SpringBoard logs it.
    struct End {
        let pid: Int
        /// The exit status SpringBoard names, such as "domain:signal(2) code:SIGABRT(6)" for a crash.
        let status: String
        let time: Date
        /// True when something asked the app to end, as the test does with `app.terminate()`.
        var requested: Bool { CrashReports.requestedEnds.contains(status) }
    }

    /// The exit statuses of an app that ended because something asked it to. A crash ends an app by another signal, such as SIGABRT or
    /// SIGSEGV, and the Mac's crash reporter takes no SIGTERM or force-quit end for a crash.
    static let requestedEnds: Set<String> = [
        // `app.terminate()` in a UI test.
        "domain:signal(2) code:SIGTERM(15)",
        // `xcrun simctl terminate`: the simulator's host asks SpringBoard to end the app.
        "domain:frontboard(10) code:force-quit(0xfbfbfbfb)",
    ]

    /// The ends of the app `app` (its bundle identifier) that `log`, SpringBoard's lines of this simulator's log, names, oldest first.
    /// SpringBoard logs "[app<com.example.app>:<pid>] Process exited: <RBSProcessExitContext| specific, status:<RBSProcessExitStatus|
    /// domain:signal(2) code:SIGABRT(6)>>." each time an app it ran ends.
    static func ends(of app: String, inLog log: String) -> [End] {
        let ends = log.split(separator: "\n").compactMap { line -> End? in
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                let message = event["eventMessage"] as? String, let stamp = event["timestamp"] as? String, let time = date(stamp),
                let exit = message.firstMatch(of: #/^\[app<(.+?)>:(\d+)\] Process exited: <RBSProcessExitContext\| (.*)>\.?$/#),
                exit.1 == app, let pid = Int(exit.2)
            else { return nil }
            let status = exit.3.firstMatch(of: #/status:<RBSProcessExitStatus\| (.+?)>/#).map { String($0.1) } ?? String(exit.3)
            return End(pid: pid, status: status, time: time)
        }
        return ends.sorted { $0.time < $1.time }
    }

    /// Each end as "pid <pid> at <time>: <status>".
    static func describe(_ ends: [End]) -> String {
        ends.map { "pid \($0.pid) at \(text($0.time)): \($0.status)" }.joined(separator: ", ")
    }

    /// SpringBoard's lines on apps that ended, from this simulator's log since `start`, read with the simulator's own `log`. The Mac's
    /// `log` cannot read the Mac's log from a simulator: it reaches the log service by name, and a simulator's processes look names up in
    /// the simulator, whose log service is the simulator's own. Reading a few minutes of the log takes a few seconds.
    static func simulatorLog(since start: Date) -> String? {
        let runner = ProcessInfo.processInfo.environment
        // The simulator runtime's folder: dyld starts a simulator's program only when DYLD_ROOT_PATH names it.
        guard let runtime = runner["DYLD_ROOT_PATH"] else { return nil }
        // A simulator's program is ended at once without the rest of this runner's description of the simulator, but the variables that
        // load XCTest and this test bundle's frameworks into every program started with them are left out.
        let environment = runner.filter { name, _ in
            !name.hasPrefix("XC") && !["DYLD_INSERT_LIBRARIES", "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH"].contains(name)
        }
        let seconds = Int(Date().timeIntervalSince(start).rounded(.up)) + 1
        return output(
            of: [
                runtime + "/usr/bin/log", "show", "--last", "\(max(seconds, 1))s", "--style", "ndjson", "--predicate",
                #"process == "SpringBoard" AND eventMessage CONTAINS "] Process exited: <RBSProcessExitContext""#,
            ], environment: environment.map { "\($0.key)=\($0.value)" }, within: 60)
    }

    /// What the program `arguments[0]` prints when run with the rest and `environment` ("NAME=value"), or nil when it does not start,
    /// fails, or runs longer than `limit` seconds.
    static func output(of arguments: [String], environment: [String], within limit: TimeInterval) -> String? {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return nil }
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, ends[1], STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addclose(&actions, ends[0])
        posix_spawn_file_actions_addclose(&actions, ends[1])
        let argv = arguments.map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer {
            for value in argv + envp { free(value) }
        }
        var pid: pid_t = 0
        let started = posix_spawn(&pid, arguments[0], &actions, nil, argv, envp)
        close(ends[1])
        guard started == 0 else {
            close(ends[0])
            return nil
        }
        // A program that hangs would hold the test for good. Until waitpid below reaps it, its pid stays its own, so the kill cannot
        // reach another process.
        let finished = OSAllocatedUnfairLock(initialState: false)
        DispatchQueue.global().asyncAfter(deadline: .now() + limit) { [pid] in
            finished.withLock { if !$0 { kill(pid, SIGKILL) } }
        }
        let printed = FileHandle(fileDescriptor: ends[0], closeOnDealloc: true).readDataToEndOfFile()
        finished.withLock { $0 = true }
        var status: Int32 = 0
        guard waitpid(pid, &status, 0) == pid, status == 0 else { return nil }
        return String(decoding: printed, as: UTF8.self)
    }

    /// Reads a report's "2026-11-07 19:33:42.6838 +0100", or a log's "2026-12-05 12:02:40.606123+0100", to the second.
    static func date(_ text: String) -> Date? {
        formatter.date(from: text.replacing(#/\.\d+ ?/#, with: " "))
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
            let name = device["name"] as? String
        else { return "simulator \(simulator), since deleted" }
        return "\(name) (\(simulator))"
    }
}

extension XCUIApplication {
    /// Add song, Create a song, Write it: a new song in the one editor.
    func openWriteIt() {
        buttons["Add song"].tap()
        let create = buttons["add-song-create"]
        XCTAssertTrue(create.appears(within: 10), "Add song did not offer Create a song")
        create.tap()
        let write = buttons["add-song-write"]
        XCTAssertTrue(write.appears(within: 5), "Create a song did not offer Write it")
        write.tap()
    }
}
