import AuthenticationServices
import CryptoKit
import Security
import SwiftUI

/// Sign in with Apple, as the app asks for it: the person's name (Apple gives it only the first time) and an identity
/// token that the server checks against Apple's public keys.
enum AppleSignIn {
    struct Credential {
        var identityToken: String
        var displayName: String?
        /// The random string whose SHA-256 hex Apple put in the token; the server hashes it and compares.
        var nonce: String
        /// Lets the server trade it at Apple for a token it can revoke when the person deletes their account.
        var authorizationCode: String?
    }

    /// A fresh random string (32 bytes as hex) for one sign-in.
    static func makeNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess { bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max) } }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// What goes in Apple's request: the lowercase SHA-256 hex of the nonce, as the server computes it.
    static func hashedNonce(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// nil when the person closed Apple's sheet.
    @MainActor
    static func request(using controller: AuthorizationController) async throws -> Credential? {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName]
        let nonce = makeNonce()
        request.nonce = hashedNonce(nonce)
        do {
            guard case .appleID(let credential) = try await controller.performRequests([request]),
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8)
            else { throw APIError(status: nil, message: "Apple did not send a sign-in. Try again.") }
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            return Credential(identityToken: token, displayName: name?.isEmpty == false ? name : nil, nonce: nonce, authorizationCode: code)
        } catch let error as ASAuthorizationError where error.code == .canceled {
            return nil
        }
    }
}
