import Foundation

@testable import PraiseLineup

/// The server's one row for this phone's push token, and the sign-ins it accepts. It answers as the backend does: a register gives the row to
/// the person who asks, an unregister takes only their own row, ending a sign-in leaves the row, and a sign-in it has ended gets a 401. What the
/// real server does is in its own repository and is not checked here.
@MainActor
final class PushServer {
    static let people = ["anna": "EC277D58-82DD-4585-A5C4-BBCAE641B7B6", "ben": "7C0AAD52-6C53-4F1B-8A5B-3D6D6B0C5E11"]
    static var now = PushServer()

    /// Whom it pushes to on this phone, with the kinds they muted.
    private(set) var row: (person: String, muted: [String])?
    /// Whose each sign-in it still accepts is.
    private(set) var alive: [String: String] = [:]
    private var signIns = 0

    enum Trouble: String {
        /// The request never reaches the server.
        case lose
        /// The server does what it says and the phone never hears.
        case unheard
        /// The server is there and answers that it failed.
        case fail
        /// The request waits on its way until `letGo`.
        case hold
    }
    /// What happens to the next request of a kind.
    var troubles: [String: Trouble] = [:]
    var offline = false
    private(set) var held: (() -> Void)?

    enum Answer {
        case status(Int, Any)
        case none
    }

    func letGo() {
        let go = held!
        held = nil
        go()
    }

    func hear(_ request: String, token: String, _ body: [String: Any], deliver: @escaping @MainActor (Answer) -> Void) {
        if offline { return deliver(.none) }
        let kind = request.hasPrefix("PUT devices/") ? "register" : request.hasPrefix("DELETE devices/") ? "unregister" : request
        switch troubles.removeValue(forKey: kind) {
        case .lose: deliver(.none)
        case .fail: deliver(.status(503, ["error": true, "reason": "Service unavailable"]))
        case .unheard:
            _ = answer(kind, token: token, body)
            deliver(.none)
        case .hold: held = { deliver(self.answer(kind, token: token, body)) }
        case nil: deliver(answer(kind, token: token, body))
        }
    }

    private func answer(_ kind: String, token: String, _ body: [String: Any]) -> Answer {
        if kind == "POST auth/test" {
            let name = body["appleUserID"] as! String
            signIns += 1
            let session = "\(name)-\(signIns)"
            alive[session] = name
            return .status(200, ["user": user(name), "token": session])
        }
        guard let person = alive[token] else { return .status(401, ["error": true, "reason": "Unauthorized"]) }
        switch kind {
        case "register": row = (person, body["muted"] as! [String])
        case "unregister": if row?.person == person { row = nil }
        case "DELETE me/session": alive[token] = nil
        case "GET me": return .status(200, user(person))
        case "GET churches": return .status(200, [Any]())
        default: fatalError("the server has no answer to \(kind)")
        }
        return .status(204, [String: Any]())
    }

    private func user(_ name: String) -> [String: Any] { ["id": Self.people[name]!, "displayName": name, "ageConfirmed16": true] }
}

/// Carries the phone's requests to `PushServer.now`; nothing leaves the Mac.
final class PushServerLink: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { body.append(buffer, count: n) }
            stream.close()
        }
        let name = "\(request.httpMethod!) \(request.url!.path.dropFirst())"
        let token = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        // Held past this call: URLSession lets a protocol answer later, from any thread.
        nonisolated(unsafe) let link = self
        let sent = body
        DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let sent = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                PushServer.now.hear(name, token: token, sent) { link.pass(on: $0) }
            }
        }
    }

    private func pass(on answer: PushServer.Answer) {
        guard case .status(let status, let body) = answer else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: body))
        client?.urlProtocolDidFinishLoading(self)
    }
}
