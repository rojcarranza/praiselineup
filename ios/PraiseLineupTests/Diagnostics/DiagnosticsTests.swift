// `DiagnosticsTests` covers what is kept and dropped from MetricKit-shaped JSON, filing two real crash reports with
// deep call stacks (`PraiseLineupTests/Fixtures/Diagnostics`) from a dispatch queue as MetricKit does, the queue's
// cap, which server answers finish a report, and an upload with no Authorization header.

import XCTest

@testable import PraiseLineup

/// PLS-125 item 4: crash, hang, launch and disk-write reports go to our own server with no personal data.
final class DiagnosticsTests: XCTestCase {
    /// Shaped like MetricKit's `MXDiagnosticPayload.jsonRepresentation()`, with the person's region in the metadata.
    private let diagnostic = """
        {"version":"1.0.0","timeStampBegin":"2026-11-07 08:00:00","timeStampEnd":"2026-11-08 08:00:00",
         "crashDiagnostics":[{"version":"1.0.0","callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":true,"callStackRootFrames":[{"binaryUUID":"AB","offsetIntoBinaryTextSegment":4096,"sampleCount":1,"binaryName":"PraiseLineup","address":4300000000}]}]},
           "diagnosticMetaData":{"appBuildVersion":"7","appVersion":"1.0","regionFormat":"NL","deviceType":"iPhone18,1","osVersion":"iPhone OS 27.0","exceptionType":1,"signal":11}}],
         "hangDiagnostics":[{"version":"1.0.0","hangDuration":"2.1 sec","diagnosticMetaData":{"regionFormat":"NL","deviceType":"iPad16,3"}}],
         "cpuExceptionDiagnostics":[{"version":"1.0.0","totalCPUTime":"90 sec"}],
         "userName":"Roj"}
        """

    private let metric = """
        {"version":"1.0.0","timeStampBegin":"2026-11-07","timeStampEnd":"2026-11-08",
         "metaData":{"appBuildVersion":"7","regionFormat":"NL","deviceType":"iPhone18,1"},
         "applicationLaunchMetrics":{"histogrammedTimeToFirstDrawKey":{"histogramNumBuckets":1}},
         "diskIOMetrics":{"cumulativeLogicalWrites":"12 MB"},
         "locationActivityMetrics":{"cumulativeBestAccuracyTime":"5 sec"}}
        """

    private func decode(_ data: Data?) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(data)) as? [String: Any])
    }

    func testDiagnosticKeepsCrashAndHangAndDropsTheRest() throws {
        let body = try decode(DiagnosticsReport.body(kind: .diagnostic, json: Data(diagnostic.utf8), appVersion: "1.0 (7)"))
        XCTAssertEqual(body["kind"] as? String, "diagnostic")
        XCTAssertEqual(body["appVersion"] as? String, "1.0 (7)")
        let payload = try XCTUnwrap(body["payload"] as? [String: Any])
        XCTAssertNotNil(payload["crashDiagnostics"])
        XCTAssertNotNil(payload["hangDiagnostics"])
        XCTAssertNil(payload["cpuExceptionDiagnostics"])
        XCTAssertNil(payload["userName"])
    }

    func testRegionIsRemovedAtAnyDepth() throws {
        for (kind, json) in [(DiagnosticsReport.Kind.diagnostic, diagnostic), (.metric, metric)] {
            let data = try XCTUnwrap(DiagnosticsReport.body(kind: kind, json: Data(json.utf8), appVersion: "1"))
            XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("regionFormat"))
            XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("\"NL\""))
        }
    }

    func testMetricKeepsLaunchAndDiskWritesOnly() throws {
        let payload = try XCTUnwrap(decode(DiagnosticsReport.body(kind: .metric, json: Data(metric.utf8), appVersion: "1"))["payload"] as? [String: Any])
        XCTAssertNotNil(payload["applicationLaunchMetrics"])
        XCTAssertNotNil(payload["diskIOMetrics"])
        XCTAssertNil(payload["locationActivityMetrics"], "location activity is not asked for")
    }

    func testNotJSONOrNothingKeptGivesNoReport() {
        XCTAssertNil(DiagnosticsReport.body(kind: .diagnostic, json: Data("nope".utf8), appVersion: "1"))
        XCTAssertNil(DiagnosticsReport.body(kind: .diagnostic, json: Data(#"{"userName":"x"}"#.utf8), appVersion: "1"))
    }

    // Issue #976: MetricKit handed the app the report of a crash 158 frames deep on its own queue, and writing that report
    // overflowed the queue thread's stack, so the app crashed again on the next launch.
    func testReportOfADeepCrashIsFiledWhole() throws {
        let raw = try fixture("sheet-crash-158-frames")
        let delivered = try crashedThreadAddresses(in: XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any]))
        XCTAssertEqual(delivered.count, 158)

        let payload = try fileOnMetricKitLikeQueue(raw)
        XCTAssertEqual(try crashedThreadAddresses(in: payload), delivered)
        XCTAssertNil(try diagnosticMetaData(in: payload)["regionFormat"])
    }

    // Issue #976: a report nested deeper than Foundation's JSON reader takes (512 levels, here and on the server) was dropped.
    // This one is the stack overflow of the crash above: 747 frames.
    func testReportDeeperThanFoundationReadsKeepsItsFirstFrames() throws {
        let raw = try fixture("report-crash-747-frames")
        XCTAssertThrowsError(try JSONSerialization.jsonObject(with: raw), "the delivered report is deeper than Foundation reads")
        let delivered = try crashedThreadAddresses(inRaw: raw)
        XCTAssertEqual(delivered.count, 747)

        let payload = try fileOnMetricKitLikeQueue(raw)
        // The first frame sits 8 levels deep in MetricKit's JSON (payload, crashDiagnostics, the crash, callStackTree, callStacks,
        // the thread, callStackRootFrames, the frame) and each next frame 2 levels deeper; frames down to maxDepth are kept.
        let kept = (DiagnosticsReport.maxDepth - 8) / 2 + 1
        let filed = try crashedThreadAddresses(in: payload)
        XCTAssertEqual(filed, Array(delivered.prefix(kept)))
        let cut = try XCTUnwrap(lastCrashedFrame(in: payload)["subFrames"] as? [Any], "the cut shows as an empty subFrames")
        XCTAssertTrue(cut.isEmpty)
        XCTAssertNil(try diagnosticMetaData(in: payload)["regionFormat"])
    }

    /// Runs the collector's filing on a dispatch queue, whose thread has the same 512 KB stack as the one MetricKit calls the app
    /// on, and returns the one report it queued, read back as the server reads it.
    private func fileOnMetricKitLikeQueue(_ json: Data) throws -> [String: Any] {
        let queue = try queue()
        let collector = DiagnosticsCollector(queue: queue, baseURL: { URL(string: "https://example.test")! }, signedIn: { false })
        let filed = expectation(description: "filed")
        DispatchQueue(label: "metrickit-like").async {
            collector.file(.diagnostic, [{ json }])
            filed.fulfill()
        }
        wait(for: [filed], timeout: 30)
        let reports = queue.pending()
        XCTAssertEqual(reports.count, 1)
        let body = try decode(Data(contentsOf: try XCTUnwrap(reports.first)))
        return try XCTUnwrap(body["payload"] as? [String: Any])
    }

    /// A crash report in the JSON MetricKit hands the app, made from the crash reports macOS wrote when TestFlight build 0.3.0 (7)
    /// ran as the iPad app on a Mac. The crashed thread is one chain of frames nested through `subFrames` as MetricKit nests them,
    /// the frame that crashed first; frames keep each binary's name, UUID, offset and address, and the other threads are as they were.
    /// `sheet-crash-158-frames`: a sheet opened without the data it reads, 158 frames deep on the main thread.
    /// `report-crash-747-frames`: the next launch, a stack overflow 747 frames deep in Foundation's JSON writer on MetricKit's
    /// queue. macOS listed only its first 21 and last 24 frames; the recursion between them is the report's six-frame cycle
    /// repeated until the frame count and recursion depth match what the report states (747 frames, 123 recursions).
    /// `regionFormat` is `JP`, the value in Xcode's sample MetricKit payload, so a test can see it removed; nothing else names a
    /// person or a computer. They are JSON under their own extension, `.metrickit`: Xcode copies every file of this folder into the
    /// test bundle, where `ContractAnswersTests` reads each `.json` file as a saved server answer and `PushKindTests` each `.payload`.
    private func fixture(_ name: String) throws -> Data {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/Diagnostics")
        return try Data(contentsOf: folder.appendingPathComponent("\(name).metrickit"))
    }

    private func crashedThread(in payload: [String: Any]) throws -> [String: Any] {
        let crash = try XCTUnwrap((payload["crashDiagnostics"] as? [[String: Any]])?.first)
        let threads = try XCTUnwrap((crash["callStackTree"] as? [String: Any])?["callStacks"] as? [[String: Any]])
        let crashed = try XCTUnwrap(threads.first { $0["threadAttributed"] as? Bool == true })
        return try XCTUnwrap((crashed["callStackRootFrames"] as? [[String: Any]])?.first)
    }

    private func diagnosticMetaData(in payload: [String: Any]) throws -> [String: Any] {
        let crash = try XCTUnwrap((payload["crashDiagnostics"] as? [[String: Any]])?.first)
        return try XCTUnwrap(crash["diagnosticMetaData"] as? [String: Any])
    }

    /// The crashed thread's frames from the top of the stack down, walked without recursion.
    private func crashedThreadAddresses(in payload: [String: Any]) throws -> [Int] {
        var frame: [String: Any]? = try crashedThread(in: payload)
        var addresses: [Int] = []
        while let current = frame {
            addresses.append(try XCTUnwrap(current["address"] as? Int))
            frame = (current["subFrames"] as? [[String: Any]])?.first
        }
        return addresses
    }

    private func lastCrashedFrame(in payload: [String: Any]) throws -> [String: Any] {
        var frame = try crashedThread(in: payload)
        while let next = (frame["subFrames"] as? [[String: Any]])?.first { frame = next }
        return frame
    }

    /// Frame addresses of a report too deep for Foundation to read, read from its text: every `"address":` between the crashed
    /// thread's `"threadAttributed":true` and the next thread. The fixtures write each frame's address before its subFrames,
    /// so the order in the text is the chain's order.
    private func crashedThreadAddresses(inRaw raw: Data) throws -> [Int] {
        let threads = String(decoding: raw, as: UTF8.self).components(separatedBy: #""threadAttributed":"#)
        let chain = try XCTUnwrap(threads.first { $0.hasPrefix("true") })
        return chain.components(separatedBy: #""address":"#).dropFirst().compactMap { Int($0.prefix { $0.isNumber }) }
    }

    private func queue() throws -> DiagnosticsQueue {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("diagnostics-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return DiagnosticsQueue(directory: dir, limit: 3)
    }

    func testQueueKeepsTheNewestAndRefusesOversizedReports() throws {
        var queue = try queue()
        for i in 0..<5 {
            queue.add(Data("\(i)".utf8))
            usleep(20_000)
        }
        XCTAssertEqual(queue.pending().count, 3)
        let kept = try queue.pending().map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
        XCTAssertEqual(kept, ["2", "3", "4"])
        queue.maxBytes = 2
        queue.add(Data("too big".utf8))
        XCTAssertEqual(queue.pending().count, 3)
    }

    func testWhichAnswersFinishAReport() {
        for status in [200, 201, 204, 400, 404, 413] { XCTAssertTrue(DiagnosticsUploader.isFinished(status: status), "\(status)") }
        for status in [401, 429, 500, 503] { XCTAssertFalse(DiagnosticsUploader.isFinished(status: status), "\(status)") }
    }

    /// The upload sends the report anonymously: no Authorization header, the path `/diagnostics`, and the queue empties on 202.
    func testFlushSendsAnonymouslyAndEmptiesTheQueue() async throws {
        let queue = try queue()
        queue.add(Data(#"{"kind":"metric"}"#.utf8))
        DiagnosticsStubProtocol.reset(status: 202)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DiagnosticsStubProtocol.self]
        let uploader = DiagnosticsUploader(queue: queue, baseURL: { URL(string: "https://example.test")! }, session: URLSession(configuration: config))
        let sent = await uploader.flush()
        XCTAssertEqual(sent, 1)
        XCTAssertTrue(queue.pending().isEmpty)
        let request = try XCTUnwrap(DiagnosticsStubProtocol.requests.first)
        XCTAssertEqual(request.url?.path, "/diagnostics")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testServerErrorKeepsTheReportForLater() async throws {
        let queue = try queue()
        queue.add(Data(#"{"kind":"metric"}"#.utf8))
        DiagnosticsStubProtocol.reset(status: 503)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DiagnosticsStubProtocol.self]
        let uploader = DiagnosticsUploader(queue: queue, baseURL: { URL(string: "https://example.test")! }, session: URLSession(configuration: config))
        let sent = await uploader.flush()
        XCTAssertEqual(sent, 0)
        XCTAssertEqual(queue.pending().count, 1)
    }
}

final class DiagnosticsStubProtocol: URLProtocol {
    nonisolated(unsafe) static var requests: [URLRequest] = []
    nonisolated(unsafe) static var status = 202
    static func reset(status: Int) {
        requests = []
        self.status = status
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.append(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
