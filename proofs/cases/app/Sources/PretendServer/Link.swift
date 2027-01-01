import Foundation

/// Carries every phone's requests to `Server.now`; nothing leaves the Mac.
package final class Link: URLProtocol {
    package override class func canInit(with request: URLRequest) -> Bool { true }
    /// The app gives a request 20 seconds, which a held one outlives on a busy Mac: how long an answer takes is the order's to say.
    package override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        var request = request
        request.timeoutInterval = 86_400
        return request
    }
    package override func stopLoading() {}

    private enum Reply {
        case heard(Int, Data)
        case lost
        /// The order says when it is heard.
        case held
    }

    package override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { body.append(buffer, count: n) }
            stream.close()
        }
        let name = "\(request.httpMethod!) \(request.url!.path.dropFirst())"
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = items.reduce(into: [String: String]()) { $0[$1.name] = $1.value }
        let saveKey = request.value(forHTTPHeaderField: "X-Save-Key")
        let token = request.value(forHTTPHeaderField: "Authorization").map { String($0.dropFirst("Bearer ".count)) } ?? ""
        // Each phone has a server address of its own, such as https://a.orders.invalid: a sign-in does not say which of a person's phones asks.
        let phone = request.url!.host()!.prefix { $0 != "." }.uppercased()
        let sent = body
        let later = Later(link: self)
        let reply: Reply = DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                let body = (try? JSONSerialization.jsonObject(with: sent)) as? [String: Any] ?? [:]
                let server = Server.now
                guard !server.isOver else { return .lost }
                let (before, ownBefore) = (server.taken.count, server.ownTaken.count)
                guard let answer = server.hear(name, on: phone, query, saveKey: saveKey, token: token, body) else { return .lost }
                let (saves, own) = (before..<server.taken.count, ownBefore..<server.ownTaken.count)
                let data = try! JSONSerialization.data(withJSONObject: answer.body, options: .fragmentsAllowed)
                let kind = Server.kind(of: name)
                if server.holds[phone] == kind, kind != nil {
                    server.holds[phone] = nil
                    server.unheard.formUnion(saves)
                    server.held[kind == .leaving ? "\(phone) leaving" : phone] = Server.Held(
                        hear: {
                            server.unheard.subtract(saves)
                            server.heard(own)
                            later.deliver(answer.status, data)
                        }, lose: { later.lose() })
                    server.onHold?(phone)
                    return .held
                }
                if kind == .saving, server.losesAnswerOf.remove(phone) != nil {
                    server.unheard.formUnion(saves)
                    return .lost
                }
                server.heard(own)
                return .heard(answer.status, data)
            }
        }
        switch reply {
        case .heard(let status, let data): deliver(status, data)
        case .lost: lose()
        case .held: break
        }
    }

    private func lose() { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }

    private func deliver(_ status: Int, _ data: Data) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// The loading system runs one request's calls at a time, and a held one makes none until its order lets it go.
    private struct Later: @unchecked Sendable {
        let link: Link
        func deliver(_ status: Int, _ data: Data) { DispatchQueue.global().async { link.deliver(status, data) } }
        func lose() { DispatchQueue.global().async { link.lose() } }
    }
}
