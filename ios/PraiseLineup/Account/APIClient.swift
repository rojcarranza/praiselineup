import Domain
import Foundation

/// Where the app talks to. Debug builds use the test server, Release builds (TestFlight, App Store) the live one;
/// `-plServer <url>` overrides it for tests and local runs, and a launch with a data root (`DataRoot`) uses no server unless it names one. The invite-link domain in the entitlements follows the same
/// split: `PraiseLineup.entitlements` (Debug) names the test server, `PraiseLineup.Release.entitlements` the live one.
enum ServerConfig {
    static let testServer = URL(string: "https://test.praiselineup.com")!
    static let liveServer = URL(string: "https://praiselineup.com")!

    /// The server a build uses unless `-plServer` says otherwise.
    static var defaultServer: URL {
        #if DEBUG
            testServer
        #else
            liveServer
        #endif
    }

    /// Where nothing listens (the discard port): a launch with a data root (the UI tests) that names no `-plServer` has no server, so a test
    /// never reaches the shared test server, which holds the church's songs, by leaving the argument out.
    static let deadServer = URL(string: "http://127.0.0.1:9")!

    static var baseURL: URL {
        UserDefaults.standard.string(forKey: "plServer").flatMap(URL.init(string:)) ?? (DataRoot.current == nil ? defaultServer : deadServer)
    }

    /// The link a leader shares: the server's own address with `/join/<code>`, the path Apple opens in the app.
    static func inviteLink(_ code: String, base: URL = baseURL) -> URL {
        base.appendingPathComponent("join").appendingPathComponent(code)
    }

    /// The calendar link a church admin shares with the congregation: the server's own address with the path it answered (`/calendar/<token>.ics`).
    static func calendarLink(path: String, base: URL = baseURL) -> URL? {
        URL(string: path, relativeTo: base)?.absoluteURL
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
    /// The server answered, but in a way this version cannot read (a contract mismatch). It has no status, and it is not offline.
    var unreadable = false
    /// The kind of refusal the server names beside its words (`signedOut`, `notAllowed`, `groupBlocked`, ...); nil from an older server or an answer without one.
    /// Read this, never the status number or the words, to tell one refusal from another.
    var code: String?
    /// A 404 after which the group could still be read: what the change names is gone, and the person is not out of the group.
    var isFromInsideGroup = false

    /// The `code` of a refusal because the owner blocked the group.
    static let groupBlockedCode = "groupBlocked"

    /// The HTTP status of a server that no longer serves this version of the app.
    static let updateRequiredStatus = 426

    var errorDescription: String? { message }
    var isOffline: Bool { status == nil && !unreadable }
    var isUnauthorized: Bool { status == 401 }
    var isNotFound: Bool { status == 404 }
    var isConflict: Bool { status == 409 }
    /// The server's minimum app version is newer than this app (`426 Upgrade Required`).
    var isUpdateRequired: Bool { status == Self.updateRequiredStatus }
    /// The owner blocked the group this request was about.
    var isGroupBlocked: Bool { code == Self.groupBlockedCode }
    /// The change may name something another leader has just removed (a song in a setlist, a set, a person with a part), which the server
    /// answers in one of these two ways for the whole change.
    var mayNameWhatIsGone: Bool { status == 404 || status == 400 }
    /// A refusal of the change that was sent, for good. Offline, a server fault, an ended sign-in, an app too old and a blocked group are not:
    /// the change waits.
    var refusesChange: Bool { !isOffline && !isUnauthorized && !isUpdateRequired && !isGroupBlocked && (400..<500).contains(status ?? 0) }
    /// The oldest version the server still serves, when it named one with the 426.
    var minimumAppVersion: String? {
        guard isUpdateRequired, let body else { return nil }
        return APIClient.decode(UpdateRequired.self, from: body)?.minimumAppVersion
    }
}

/// The phone's sign-in changed while a request was on its way, so its answer, a refusal included, belongs to nobody here (#1356, #1357).
/// Deliberately not an `APIError`: nothing that reads the server's answers must see it.
struct SignInChanged: Error {}

/// The body of a 426: the server's reason and the oldest app version it still serves.
struct UpdateRequired: Decodable, Equatable {
    var reason: String?
    var minimumAppVersion: String?
}

/// A thin JSON client for the PraiseLineup API: bearer token, ISO 8601 dates, the server's `{"reason": ...}` errors.
/// A request sent with a sign-in throws `SignInChanged` when `token` no longer gives that sign-in once it is answered or fails. A request that
/// must be heard whatever the phone does meanwhile takes a copy whose `token` gives one fixed sign-in.
struct APIClient: Sendable {
    var baseURL: URL
    var session: URLSession = .shared
    var token: @Sendable () -> String? = { nil }
    /// Sent as `X-App-Version` so the server can tell an app it no longer serves to update.
    var appVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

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

    private struct Failure: Decodable {
        var reason: String?
        var code: String?
    }

    enum Method: String, Codable, Sendable {
        case get = "GET"
        case post = "POST"
        case put = "PUT"
        case patch = "PATCH"
        case delete = "DELETE"
    }

    /// A request whose answer is a JSON value.
    func value<R: Decodable>(_ method: Method, _ path: String, body: (any Encodable)? = nil) async throws -> R {
        try read(try await raw(method, path, body), of: method, path)
    }

    /// A save whose body is built already, named by a key the server knows it by when it is sent again (`UnansweredSave`).
    func value<R: Decodable>(_ method: Method, _ path: String, sending body: Data?, saveKey: String) async throws -> R {
        try read(try await raw(method, path, nil, sending: body.map { ($0, "application/json") }, saveKey: saveKey), of: method, path)
    }

    private func read<R: Decodable>(_ data: Data, of method: Method, _ path: String) throws -> R {
        do { return try Self.decoder.decode(R.self, from: data) } catch {
            PLLog.sync.error(
                "\(method.rawValue, privacy: .public) \(PLLog.path(path), privacy: .public) answer not decoded: \(PLLog.describe(error), privacy: .public)"
            )
            throw APIError(status: nil, message: "The server answered in a way this version cannot read.", unreadable: true)
        }
    }

    /// A request whose answer has no body.
    func run(_ method: Method, _ path: String, body: (any Encodable)? = nil) async throws {
        _ = try await raw(method, path, body)
    }

    /// `value(_:_:sending:saveKey:)` for a save whose answer has no body.
    func run(_ method: Method, _ path: String, sending body: Data?, saveKey: String) async throws {
        _ = try await raw(method, path, nil, sending: body.map { ($0, "application/json") }, saveKey: saveKey)
    }

    /// Has the server end `session`, asked with that session. Asked once: when the server is not reached, the session runs out on its own.
    func endSession(_ session: String) async {
        var ending = self
        ending.token = { session }
        try? await ending.run(.delete, "me/session")
    }

    /// A request whose answer is the bytes themselves, such as a profile photo.
    /// `fresh` skips the phone's web cache: a picture that changed must not come back as the old bytes the cache kept.
    func bytes(_ method: Method, _ path: String, fresh: Bool = false) async throws -> Data {
        try await raw(method, path, nil, fresh: fresh)
    }

    /// A request that sends `data` as it is (a JPEG, with its content type) and reads a JSON answer.
    func value<R: Decodable>(_ method: Method, _ path: String, sending data: Data, as contentType: String) async throws -> R {
        let answer = try await raw(method, path, nil, sending: (data, contentType))
        do { return try Self.decoder.decode(R.self, from: answer) } catch {
            PLLog.sync.error(
                "\(method.rawValue, privacy: .public) \(PLLog.path(path), privacy: .public) answer not decoded: \(PLLog.describe(error), privacy: .public)"
            )
            throw APIError(status: nil, message: "The server answered in a way this version cannot read.")
        }
    }

    private func raw(
        _ method: Method, _ path: String, _ body: (any Encodable)?, sending: (data: Data, type: String)? = nil, saveKey: String? = nil, fresh: Bool = false
    ) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!.absoluteURL, timeoutInterval: 20)
        if fresh { request.cachePolicy = .reloadIgnoringLocalCacheData }
        request.httpMethod = method.rawValue
        if let appVersion { request.setValue(appVersion, forHTTPHeaderField: "X-App-Version") }
        if let saveKey { request.setValue(saveKey, forHTTPHeaderField: "X-Save-Key") }
        let sentWith = token()
        if let token = sentWith { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try Self.encoder.encode(body)
        } else if let sending {
            request.setValue(sending.type, forHTTPHeaderField: "Content-Type")
            request.httpBody = sending.data
        }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch {
            try checkSignIn(sentWith)
            PLLog.sync.error(
                "\(method.rawValue, privacy: .public) \(PLLog.path(path), privacy: .public) was not sent: \(PLLog.describe(error), privacy: .public)"
            )
            throw APIError(status: nil, message: "You are offline, or the server cannot be reached.")
        }
        try checkSignIn(sentWith)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            PLLog.sync.error("\(method.rawValue, privacy: .public) \(PLLog.path(path), privacy: .public) was refused with status \(status, privacy: .public)")
            let failure = try? Self.decoder.decode(Failure.self, from: data)
            throw APIError(status: status, message: Self.words(status: status, reason: failure?.reason), body: data, code: failure?.code)
        }
        return data
    }

    private func checkSignIn(_ sentWith: String?) throws {
        if let sentWith, token() != sentWith { throw SignInChanged() }
    }

    /// The server's reason when it gave one; otherwise a plain sentence for the status.
    private static func words(status: Int, reason: String?) -> String {
        if let reason, !reason.isEmpty { return reason }
        switch status {
        case 401: return String(localized: "Your sign-in has ended. Sign in again.")
        case 404: return String(localized: "That was not found.")
        case APIError.updateRequiredStatus: return String(localized: "This version of PraiseLineup is too old to sync. Update the app.")
        default: return String(localized: "Something went wrong on the server. Try again.")
        }
    }
}
