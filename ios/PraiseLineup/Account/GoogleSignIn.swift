import AuthenticationServices
import Foundation

/// Sign in with Google (PLS-172): Google's own sign-in page in the system's web sign-in sheet, with PKCE in place of a client
/// secret, so no Google SDK and nothing secret ship in the app. Google answers with an ID token that the server checks against
/// Google's public keys, as it checks Apple's. The person's name comes from that token on the server; no email address is asked for.
enum GoogleSignIn {
    struct Credential: Equatable {
        var idToken: String
        /// The random string whose SHA-256 hex Google put in the token; the server hashes it and compares, as for Apple.
        var nonce: String
    }

    /// Opens Google's page for the address and returns the address it came back to.
    typealias Authenticate = (URL) async throws -> URL
    typealias Transport = (URLRequest) async throws -> (Data, Int)

    /// The iOS client id this build was given (Info.plist, from Infisical through the git-ignored xcconfig); empty when the build has none.
    nonisolated static var buildClientID: String {
        (Bundle.main.object(forInfoDictionaryKey: "PLGoogleClientID") as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// Only the person's Google id and name: both are basic sign-in details Google lets any app ask for without a review.
    static let scopes = "openid profile"

    /// Google sends an iOS client's sign-in back to the client id written backwards, a scheme only this app's sheet waits for:
    /// "123-abc.apps.googleusercontent.com" becomes "com.googleusercontent.apps.123-abc".
    static func callbackScheme(clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    static func redirectURI(clientID: String) -> String { "\(callbackScheme(clientID: clientID)):/oauthredirect" }

    static func authorizeURL(clientID: String, challenge: String, state: String, hashedNonce: String) -> URL {
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: clientID), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirectURI(clientID: clientID)), .init(name: "scope", value: scopes),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "code_challenge", value: challenge),
            .init(name: "state", value: state), .init(name: "nonce", value: hashedNonce),
            // A phone often has more than one Google account in Safari: Google asks which one every time.
            .init(name: "prompt", value: "select_account"),
        ]
        return c.url!
    }

    /// Trades the one-time code for Google's tokens. An iOS client has no secret: the PKCE verifier proves it is the app that asked.
    static func exchange(code: String, verifier: String, clientID: String) -> URLRequest {
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let fields = [
            ("grant_type", "authorization_code"), ("code", code), ("redirect_uri", redirectURI(clientID: clientID)),
            ("client_id", clientID), ("code_verifier", verifier),
        ]
        r.httpBody = Data(fields.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&").utf8)
        return r
    }

    nonisolated static func liveTransport(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// nil when the person closed Google's page or said no to it. Throws, in words a person reads, when Google's answer is not a sign-in.
    @MainActor
    static func request(clientID: String, authenticate: Authenticate, transport: Transport = liveTransport) async throws -> Credential? {
        let verifier = SpotifyPKCE.makeVerifier()
        let state = UUID().uuidString
        let nonce = AppleSignIn.makeNonce()
        let url = authorizeURL(clientID: clientID, challenge: SpotifyPKCE.challenge(for: verifier), state: state, hashedNonce: AppleSignIn.hashedNonce(nonce))
        let back: URL
        do { back = try await authenticate(url) } catch { return nil }
        let items = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
        // "access_denied": the person said no on Google's page, which is the same as closing it.
        if item("error") == "access_denied" { return nil }
        guard item("state") == state, let code = item("code") else {
            throw APIError(status: nil, message: String(localized: "Google did not send a sign-in. Try again."))
        }
        let data: Data
        let status: Int
        do { (data, status) = try await transport(exchange(code: code, verifier: verifier, clientID: clientID)) } catch {
            throw APIError(status: nil, message: String(localized: "Could not reach Google. Check your connection and try again."))
        }
        guard status == 200, let granted = try? JSONDecoder().decode(Granted.self, from: data), !granted.idToken.isEmpty else {
            throw APIError(status: nil, message: String(localized: "Google did not accept the sign-in. Try again."))
        }
        return Credential(idToken: granted.idToken, nonce: nonce)
    }

    private struct Granted: Decodable {
        var idToken: String
        enum CodingKeys: String, CodingKey { case idToken = "id_token" }
    }
}
