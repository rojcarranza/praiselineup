import Foundation

/// Where the app talks to. The test server until the live one exists (backend piece 4); `-peServer <url>` overrides it
/// for tests and local runs.
enum ServerConfig {
    static let testServer = URL(string: "https://pe-staging-787719535233.europe-west4.run.app")!

    static var baseURL: URL {
        UserDefaults.standard.string(forKey: "peServer").flatMap(URL.init(string:)) ?? testServer
    }

    /// The link a leader shares: the server's own address with `/join/<code>`, the path Apple opens in the app.
    static func inviteLink(_ code: String, base: URL = baseURL) -> URL {
        base.appendingPathComponent("join").appendingPathComponent(code)
    }

    /// The code in `https://<server>/join/<code>`; nil for any other link.
    static func inviteCode(in url: URL) -> String? {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0] == "join" else { return nil }
        let code = InviteCode.format(parts[1])
        return InviteCode.isComplete(code) ? code : nil
    }
}

/// What went wrong with a request, in words a person can read.
struct APIError: Error, Equatable, LocalizedError {
    /// The HTTP status; nil when the request never reached the server.
    var status: Int?
    var message: String
    /// The answer's body on a failure, for the few that carry data (a 409 on a song holds the server's copy).
    var body: Data?

    var errorDescription: String? { message }
    var isOffline: Bool { status == nil }
    var isUnauthorized: Bool { status == 401 }
    var isNotFound: Bool { status == 404 }
    var isConflict: Bool { status == 409 }
}

/// A thin JSON client for the Play Skillfully API: bearer token, ISO 8601 dates, the server's `{"reason": ...}` errors.
struct APIClient: Sendable {
    var baseURL: URL
    var session: URLSession = .shared
    var token: @Sendable () -> String? = { nil }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// A date the way the server's `since` reads it.
    static func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    /// A JSON value the way `value` reads one, for an error body.
    static func decode<R: Decodable>(_ type: R.Type, from data: Data) -> R? { try? decoder.decode(R.self, from: data) }

    /// A value as a request body sends it, to measure what a request will carry.
    static func encode(_ value: some Encodable) throws -> Data { try encoder.encode(value) }

    private struct Failure: Decodable { var reason: String? }

    enum Method: String, Sendable { case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE" }

    /// A request whose answer is a JSON value.
    func value<R: Decodable>(_ method: Method, _ path: String, body: (any Encodable)? = nil) async throws -> R {
        let data = try await raw(method, path, body)
        do { return try Self.decoder.decode(R.self, from: data) }
        catch { throw APIError(status: nil, message: "The server answered in a way this version cannot read.") }
    }

    /// A request whose answer has no body.
    func run(_ method: Method, _ path: String, body: (any Encodable)? = nil) async throws {
        _ = try await raw(method, path, body)
    }

    private func raw(_ method: Method, _ path: String, _ body: (any Encodable)?) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!.absoluteURL, timeoutInterval: 20)
        request.httpMethod = method.rawValue
        if let token = token() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try Self.encoder.encode(body)
        }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch { throw APIError(status: nil, message: "You are offline, or the server cannot be reached.") }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let reason = (try? Self.decoder.decode(Failure.self, from: data))?.reason
            throw APIError(status: status, message: Self.words(status: status, reason: reason), body: data)
        }
        return data
    }

    /// The server's reason when it gave one; otherwise a plain sentence for the status.
    private static func words(status: Int, reason: String?) -> String {
        if let reason, !reason.isEmpty { return reason }
        switch status {
        case 401: return "Your sign-in has ended. Sign in again."
        case 404: return "That was not found."
        default: return "Something went wrong on the server. Try again."
        }
    }
}
