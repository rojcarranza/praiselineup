import Foundation

/// The outside service, which writes down every request the app sends it, whole. Nothing leaves the Mac.
final class SignalService: URLProtocol, @unchecked Sendable {
    static let address = "https://signals.invalid/v2/"
    /// The requests in the order they left, each as its signal and everything in it that a signal has no need of.
    @MainActor private static var heard: [String] = []
    @MainActor private static var numbers: [String] = []
    @MainActor private static var sessions: [String] = []

    @MainActor static func startCase() {
        heard = []
        numbers = []
        sessions = []
    }

    @MainActor static var said: String { heard.isEmpty ? "nothing" : heard.joined(separator: " > ") }

    /// Every signal sent so far has arrived. A signal leaves on a background task of this priority, and those start in order, so once a later
    /// one has run, the request is under way or over. The later one is not awaited itself, which would raise its priority above the signal's.
    @MainActor static func settle() async {
        await withCheckedContinuation { turn in Task.detached(priority: .utility) { turn.resume() } }
        while !(await URLSession.shared.allTasks).isEmpty { try? await Task.sleep(for: .milliseconds(2)) }
    }

    @MainActor private static func hear(_ request: URLRequest, _ body: Data) {
        var more: [String] = []
        if request.url?.absoluteString != address { more.append("to \(request.url?.absoluteString ?? "nowhere")") }
        for (name, value) in (request.allHTTPHeaderFields ?? [:]).sorted(by: { $0.key < $1.key })
        where !["Content-Type", "Content-Length"].contains(name) { more.append("\(name): \(value)") }
        guard let list = try? JSONSerialization.jsonObject(with: body) as? [[String: Any]], list.count == 1, var entry = list.first else {
            heard.append("no signal: \(String(decoding: body, as: UTF8.self))")
            return
        }
        /// The place of a random number among those of this case; one that is not made as a random number is shown as it is.
        func place(_ key: String, in known: inout [String], where random: (String) -> Bool) -> String {
            guard let text = entry.removeValue(forKey: key) as? String, random(text) else { return "?" }
            if !known.contains(text) { known.append(text) }
            return "\(known.firstIndex(of: text)!)"
        }
        let who = place("clientUser", in: &numbers) { $0.count == 64 && $0.allSatisfy(\.isHexDigit) }
        let run = place("sessionID", in: &sessions) { UUID(uuidString: $0) != nil }
        let type = entry.removeValue(forKey: "type") as? String ?? "?"
        let payload = entry.removeValue(forKey: "payload") as? [String: Any] ?? ["payload": "?"]
        if entry["appID"] as? String == "local-check" { entry["appID"] = nil }
        more += entry.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
        let beside = payload.sorted { $0.key < $1.key }.map { " \($0.key)=\($0.value)" }.joined()
        heard.append("\(who).\(run) \(type)\(beside)" + more.map { " with \($0)" }.joined())
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let sent = request, body = request.wholeBody
        DispatchQueue.main.sync { MainActor.assumeIsolated { Self.hear(sent, body) } }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: sent.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension URLRequest {
    var wholeBody: Data {
        var body = httpBody ?? Data()
        if let stream = httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { body.append(buffer, count: n) }
            stream.close()
        }
        return body
    }
}
