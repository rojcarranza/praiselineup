import XCTest
@testable import PraiseEverywhere

/// PLS-125 item 4: crash, hang, launch and disk-write reports go to our own server with no personal data.
final class DiagnosticsTests: XCTestCase {
    /// Shaped like MetricKit's `MXDiagnosticPayload.jsonRepresentation()`, with the person's region in the metadata.
    private let diagnostic = """
    {"version":"1.0.0","timeStampBegin":"2026-11-07 08:00:00","timeStampEnd":"2026-11-08 08:00:00",
     "crashDiagnostics":[{"version":"1.0.0","callStackTree":{"callStackPerThread":true,"callStacks":[{"threadAttributed":true,"callStackRootFrames":[{"binaryUUID":"AB","offsetIntoBinaryTextSegment":4096,"sampleCount":1,"binaryName":"PraiseEverywhere","address":4300000000}]}]},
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

    private func queue() throws -> DiagnosticsQueue {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("diagnostics-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return DiagnosticsQueue(directory: dir, limit: 3)
    }

    func testQueueKeepsTheNewestAndRefusesOversizedReports() throws {
        var queue = try queue()
        for i in 0..<5 { queue.add(Data("\(i)".utf8)); usleep(20_000) }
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
    static func reset(status: Int) { requests = []; self.status = status }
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
