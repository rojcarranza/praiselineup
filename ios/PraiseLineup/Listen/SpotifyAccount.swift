import CryptoKit
import Foundation
import Security

/// PKCE for Spotify's sign-in (PLS-64 piece two): the app proves itself with a one-time verifier instead of a client secret, so nothing secret ships in the app.
enum SpotifyPKCE {
    /// 64 characters from the unreserved set RFC 7636 allows (43 to 128 are valid).
    static func makeVerifier() -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        return String((0..<64).map { _ in alphabet.randomElement(using: &generator)! })
    }

    /// base64url(SHA-256(verifier)) with no padding.
    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

/// What Spotify's sign-in gave this device. It lives in the Keychain, marked this device only, and never reaches the PraiseLineup server.
struct SpotifyTokens: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    /// When the person signed in: the refresh token lasts six months from then.
    var signedInAt: Date
    var displayName: String

    /// Spotify refreshes keep the six months counted from this sign-in, so the month to sign in again is fixed by it.
    var signInAgainBy: Date { Calendar.current.date(byAdding: .month, value: 6, to: signedInAt) ?? signedInAt }
    func isExpired(at now: Date = Date()) -> Bool { now >= expiresAt.addingTimeInterval(-60) }
}

protocol SpotifyTokenStorage: AnyObject {
    var tokens: SpotifyTokens? { get set }
}

final class KeychainSpotifyStorage: SpotifyTokenStorage {
    static let keychainService = "com.rojcarranza.praiselineup.spotify"
    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: KeychainSpotifyStorage.keychainService, kSecAttrAccount as String: "tokens",
    ]
    var tokens: SpotifyTokens? {
        get {
            var q = query
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: CFTypeRef?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return try? JSONDecoder().decode(SpotifyTokens.self, from: data)
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue, let data = try? JSONEncoder().encode(newValue) else { return }
            var q = query
            q[kSecValueData as String] = data
            // This device only: not in iCloud Keychain, not in a backup restored on another device.
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}

final class MemorySpotifyStorage: SpotifyTokenStorage {
    var tokens: SpotifyTokens?
    init(tokens: SpotifyTokens? = nil) { self.tokens = tokens }
}

/// The requests Spotify's sign-in and Web API take. Pure, so the tests read exactly what is sent.
enum SpotifyRequests {
    static let redirectURI = "praiselineup-spotify://callback"
    static let callbackScheme = "praiselineup-spotify"
    /// app-remote-control lets the Spotify app take play, pause and seek; user-read-private stays so Spotify's consent screen and existing sign-ins do not change (the account's name needs no scope).
    static let scopes = "app-remote-control user-read-private"

    static func authorizeURL(clientID: String, challenge: String, state: String) -> URL {
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            .init(name: "client_id", value: clientID), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirectURI), .init(name: "scope", value: scopes),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "code_challenge", value: challenge),
            .init(name: "state", value: state),
        ]
        return c.url!
    }

    private static func form(_ fields: [(String, String)]) -> URLRequest {
        var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        // Spotify's token address answers with cookies, which the shared session would save; the privacy policy says the app does not keep them.
        r.httpShouldHandleCookies = false
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        r.httpBody = Data(fields.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&").utf8)
        return r
    }

    static func exchange(code: String, verifier: String, clientID: String) -> URLRequest {
        form([("grant_type", "authorization_code"), ("code", code), ("redirect_uri", redirectURI), ("client_id", clientID), ("code_verifier", verifier)])
    }

    static func refresh(token: String, clientID: String) -> URLRequest {
        form([("grant_type", "refresh_token"), ("refresh_token", token), ("client_id", clientID)])
    }

    static func bearer(_ url: URL, token: String) -> URLRequest {
        var r = URLRequest(url: url)
        r.httpShouldHandleCookies = false
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return r
    }

    static func me(token: String) -> URLRequest { bearer(URL(string: "https://api.spotify.com/v1/me")!, token: token) }
}

enum SpotifyFailure: Error, Equatable {
    case notConfigured, cancelled, notOnList, notPremium, signedOut
    case network(String)

    /// What a person reads, in plain words.
    var message: String {
        switch self {
        case .notConfigured: String(localized: "Spotify is not set up in this build.")
        case .cancelled: String(localized: "Spotify sign-in was cancelled.")
        case .notOnList: String(localized: "This Spotify account is not on the list that can use Spotify here yet. Listen still opens the Spotify app.")
        case .notPremium: String(localized: "Playing songs from inside the app needs Spotify Premium. Listen still opens the Spotify app.")
        case .signedOut: String(localized: "Spotify needs you to sign in again.")
        case .network(let m): m
        }
    }
}

/// Connect Spotify (Settings and Listen): a device-only PKCE sign-in, token refresh and sign-out. One person's own Spotify, kept on their device.
@MainActor @Observable
final class SpotifyAccount {
    typealias Transport = (URLRequest) async throws -> (Data, Int)
    /// Opens Spotify's sign-in sheet for the address and returns the address it came back to.
    typealias Authenticate = (URL) async throws -> URL

    let clientID: String
    private(set) var tokens: SpotifyTokens?
    private(set) var problem: SpotifyFailure?
    private(set) var isConnecting = false
    private let storage: SpotifyTokenStorage
    private let transport: Transport
    private let now: () -> Date
    /// A sign-in or a new token still on its way when the person disconnects, or this device is erased, is not kept: `send` compares this.
    private var disconnects = 0

    /// The client id this build was given (Info.plist, from Infisical through the git-ignored xcconfig); empty when the build has none.
    nonisolated static var buildClientID: String {
        (Bundle.main.object(forInfoDictionaryKey: "PLSpotifyClientID") as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    init(
        clientID: String = SpotifyAccount.buildClientID, storage: SpotifyTokenStorage = KeychainSpotifyStorage(),
        transport: @escaping Transport = SpotifyAccount.liveTransport, now: @escaping () -> Date = Date.init
    ) {
        self.clientID = clientID
        self.storage = storage
        self.transport = transport
        self.now = now
        tokens = storage.tokens
    }

    nonisolated static func liveTransport(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.keepingNoAnswers.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    var isAvailable: Bool { !clientID.isEmpty }
    var isConnected: Bool { tokens != nil }

    func connect(authenticate: Authenticate) async {
        guard isAvailable else {
            problem = .notConfigured
            return
        }
        // A second tap while the first sign-in runs opens no second one.
        guard !isConnecting else { return }
        isConnecting = true
        problem = nil
        let began = disconnects
        defer { isConnecting = false }
        do {
            let verifier = SpotifyPKCE.makeVerifier()
            let state = UUID().uuidString
            let url = SpotifyRequests.authorizeURL(clientID: clientID, challenge: SpotifyPKCE.challenge(for: verifier), state: state)
            let back: URL
            do { back = try await authenticate(url) } catch { throw SpotifyFailure.cancelled }
            guard began == disconnects else { throw SpotifyFailure.cancelled }
            let items = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard items.first(where: { $0.name == "state" })?.value == state, let code = items.first(where: { $0.name == "code" })?.value else {
                throw SpotifyFailure.cancelled
            }
            let granted = try await token(SpotifyRequests.exchange(code: code, verifier: verifier, clientID: clientID))
            // Who this is, and whether the account may use this app: Spotify refuses an account that is not on this app's list.
            let (data, status) = try await send(SpotifyRequests.me(token: granted.accessToken))
            if status == 403 { throw SpotifyFailure.notOnList }
            guard status == 200, let me = try? JSONDecoder().decode(Me.self, from: data) else {
                throw SpotifyFailure.network(String(localized: "Spotify did not answer. Try again."))
            }
            // Premium is not read here: Spotify no longer says it for new apps' accounts. The Spotify app says whether it can play on demand
            // once the App Remote connects (`SpotifyPlayback`), and Play then refuses a free account with `.notPremium`.
            // Without a refresh token the sign-in would end after an hour, so it is not kept.
            guard let refresh = granted.refreshToken, !refresh.isEmpty else {
                throw SpotifyFailure.network(String(localized: "Spotify did not give a lasting sign-in. Try again."))
            }
            let value = SpotifyTokens(
                accessToken: granted.accessToken, refreshToken: refresh, expiresAt: now().addingTimeInterval(granted.expiresIn),
                signedInAt: now(), displayName: me.displayName ?? me.id)
            tokens = value
            storage.tokens = value
        } catch let failure as SpotifyFailure {
            // Disconnected meanwhile: nothing is wrong, and an erased phone shows nothing of it.
            if began == disconnects { problem = failure }
        } catch {
            problem = .network(String(localized: "Could not reach Spotify. Check your connection and try again."))
        }
    }

    func disconnect() {
        disconnects += 1
        tokens = nil
        storage.tokens = nil
        problem = nil
    }

    /// Spotify's tracks for a search, with a token from `validAccessToken`: several searches share one refresh.
    func search(title: String, token: String) async throws -> [SpotifyTrack] {
        let (data, status) = try await send(SpotifySearch.request(title: title, token: token))
        guard status == 200 else { throw SpotifyFailure.network(String(localized: "Spotify did not answer. Try again.")) }
        return SpotifySearch.tracks(from: data)
    }

    /// An access token that is good now, refreshed when the hour is up. Signs the person out when Spotify refuses the refresh (the six months are over).
    func validAccessToken() async throws -> String {
        guard var current = tokens else { throw SpotifyFailure.signedOut }
        if !current.isExpired(at: now()) { return current.accessToken }
        let (data, status) = try await send(SpotifyRequests.refresh(token: current.refreshToken, clientID: clientID))
        // Only Spotify saying the refresh token is no longer good (revoked, or the six months are over) signs the person out.
        if status == 400 || status == 401, String(decoding: data, as: UTF8.self).contains("invalid_grant") {
            disconnect()
            problem = .signedOut
            throw SpotifyFailure.signedOut
        }
        guard status == 200, let granted = try? JSONDecoder().decode(Granted.self, from: data) else {
            throw SpotifyFailure.network(String(localized: "Spotify did not answer. Try again."))
        }
        current.accessToken = granted.accessToken
        current.expiresAt = now().addingTimeInterval(granted.expiresIn)
        if let r = granted.refreshToken, !r.isEmpty { current.refreshToken = r }
        tokens = current
        storage.tokens = current
        return current.accessToken
    }

    private struct Granted: Decodable {
        var accessToken: String, expiresIn: TimeInterval, refreshToken: String?
        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case expiresIn = "expires_in"
            case refreshToken = "refresh_token"
        }
    }
    private struct Me: Decodable {
        var id: String, displayName: String?
        enum CodingKeys: String, CodingKey {
            case id
            case displayName = "display_name"
        }
    }

    private func send(_ request: URLRequest) async throws -> (Data, Int) {
        let began = disconnects
        let answer: (Data, Int)
        do { answer = try await transport(request) } catch {
            throw SpotifyFailure.network(String(localized: "Could not reach Spotify. Check your connection and try again."))
        }
        guard began == disconnects else { throw SpotifyFailure.signedOut }
        return answer
    }

    private func token(_ request: URLRequest) async throws -> Granted {
        let (data, status) = try await send(request)
        guard status == 200, let granted = try? JSONDecoder().decode(Granted.self, from: data) else {
            // In development mode Spotify can refuse a sign-in itself when the account is not on the list.
            throw status == 403 ? SpotifyFailure.notOnList : SpotifyFailure.network(String(localized: "Spotify did not accept the sign-in. Try again."))
        }
        return granted
    }
}
