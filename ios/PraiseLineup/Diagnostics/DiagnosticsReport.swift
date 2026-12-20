import Foundation

/// What leaves the phone in a crash, hang, launch or disk-write report (PLS-125 item 4).
/// Apple's MetricKit hands the app a JSON document; this keeps only the parts the project reads and drops the rest,
/// so no person, song, group, account or free text can travel with it. The reports are anonymous: no sign-in token is sent.
enum DiagnosticsReport {
    enum Kind: String, Codable, Sendable { case diagnostic, metric }

    /// The top-level parts kept from a diagnostic payload: crashes, hangs and disk-write exceptions.
    static let diagnosticKeys: Set<String> = [
        "crashDiagnostics", "hangDiagnostics", "diskWriteExceptionDiagnostics", "timeStampBegin", "timeStampEnd", "version",
    ]
    /// The top-level parts kept from a metric payload: launch time and disk writes.
    static let metricKeys: Set<String> = ["applicationLaunchMetrics", "diskIOMetrics", "metaData", "timeStampBegin", "timeStampEnd", "version"]
    /// Keys dropped at any depth: the person's region and format settings.
    static let droppedKeys: Set<String> = ["regionFormat"]
    /// The deepest level of MetricKit's JSON a report keeps whole. Foundation's JSON reader, in the app and on the server alike,
    /// refuses more than 512 levels; a report's envelope adds one level and `capped` leaves an emptied array or object one level
    /// below this. MetricKit nests each call-stack frame inside the one before it, two levels a frame, so a crash about 250 frames
    /// deep reaches it.
    static let maxDepth = 510

    /// The body of `POST /diagnostics`: `{"kind": ..., "appVersion": ..., "payload": {...}}`; nil when `json` is not a JSON object.
    /// Reading and writing JSON recurse once per level, up to `maxDepth` levels, which takes a little over 1 MB of stack: more than the
    /// 512 KB of a dispatch queue's thread, such as the one MetricKit calls the app on, so `DiagnosticsCollector` runs it on a
    /// thread of its own.
    static func body(kind: Kind, json: Data, appVersion: String) -> Data? {
        guard let object = try? JSONSerialization.jsonObject(with: capped(json)) as? [String: Any] else { return nil }
        let keep = kind == .diagnostic ? diagnosticKeys : metricKeys
        let kept = object.filter { keep.contains($0.key) }.mapValues(strip)
        guard !kept.isEmpty else { return nil }
        let envelope: [String: Any] = ["kind": kind.rawValue, "appVersion": appVersion, "payload": kept]
        return try? JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
    }

    private static func strip(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            return dictionary.filter { !droppedKeys.contains($0.key) }.mapValues(strip)
        }
        if let array = value as? [Any] { return array.map(strip) }
        return value
    }

    /// `json` with every array or object that starts deeper than `maxDepth` left empty, so Foundation can read it. A call stack
    /// deeper than that keeps its first frames, the ones MetricKit lists first, and its last kept frame's `subFrames` is `[]`.
    /// It works on the bytes in one pass with a counter instead of recursion, so no depth can overflow the stack; a bracket
    /// inside a string is skipped with the string. Invalid JSON stays invalid, and the reader refuses it.
    static func capped(_ json: Data) -> Data {
        var kept = Data()
        kept.reserveCapacity(json.count)
        var depth = 0
        var inString = false
        var escaped = false
        // The depth of the container being emptied, while one is.
        var emptying: Int?
        for byte in json {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
            } else if byte == UInt8(ascii: "\"") {
                inString = true
            } else if byte == UInt8(ascii: "{") || byte == UInt8(ascii: "[") {
                depth += 1
                if emptying == nil, depth > maxDepth {
                    emptying = depth
                    kept.append(byte)
                    continue
                }
            } else if byte == UInt8(ascii: "}") || byte == UInt8(ascii: "]") {
                let closing = depth
                depth -= 1
                if emptying == closing {
                    emptying = nil
                    kept.append(byte)
                    continue
                }
            }
            if emptying == nil { kept.append(byte) }
        }
        return kept
    }
}

/// Reports waiting to be sent, one file each in the app's own folder. A report leaves only while a person is signed in
/// (Just me keeps everything on the device), and a cap keeps the folder small.
struct DiagnosticsQueue: Sendable {
    var directory: URL
    var limit = 20
    /// A single report larger than this is dropped; the server refuses bigger ones too.
    var maxBytes = 512 * 1024

    static var standard: DiagnosticsQueue {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DiagnosticsQueue(directory: base.appendingPathComponent("Diagnostics", isDirectory: true))
    }

    func add(_ body: Data) {
        guard body.count <= maxBytes else { return }
        let manager = FileManager.default
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? body.write(to: directory.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
        let files = pending()
        for old in files.dropLast(limit) { try? manager.removeItem(at: old) }
    }

    /// Waiting reports, oldest first.
    func pending() -> [URL] {
        let keys: [URLResourceKey] = [.creationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return a == b ? $0.lastPathComponent < $1.lastPathComponent : a < b
        }
    }

    func remove(_ file: URL) { try? FileManager.default.removeItem(at: file) }
}

/// Sends waiting reports to the project's own server, in the background and never in the way of the person.
actor DiagnosticsUploader {
    private let queue: DiagnosticsQueue
    private let baseURL: @Sendable () -> URL
    private let session: URLSession

    init(queue: DiagnosticsQueue, baseURL: @escaping @Sendable () -> URL, session: URLSession = .shared) {
        self.queue = queue
        self.baseURL = baseURL
        self.session = session
    }

    /// A report is done with when the server took it or will never take it (it said the report is bad, too big or unknown here);
    /// it waits for another try on any other answer or when the server cannot be reached.
    static func isFinished(status: Int) -> Bool {
        (200..<300).contains(status) || [400, 404, 413, 422].contains(status)
    }

    @discardableResult
    func flush() async -> Int {
        var sent = 0
        for file in queue.pending() {
            guard let body = try? Data(contentsOf: file) else {
                queue.remove(file)
                continue
            }
            var request = URLRequest(url: baseURL().appendingPathComponent("diagnostics"), timeoutInterval: 20)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            guard let (_, response) = try? await session.upload(for: request, from: body),
                let status = (response as? HTTPURLResponse)?.statusCode
            else { return sent }
            guard Self.isFinished(status: status) else { return sent }
            queue.remove(file)
            if (200..<300).contains(status) { sent += 1 }
        }
        return sent
    }
}
