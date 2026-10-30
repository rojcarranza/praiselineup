import AuthenticationServices
import SwiftUI

/// Sign in with Apple, as the app asks for it: the person's name (Apple gives it only the first time) and an identity
/// token that the server checks against Apple's public keys.
enum AppleSignIn {
    struct Credential {
        var identityToken: String
        var displayName: String?
    }

    /// nil when the person closed Apple's sheet.
    @MainActor
    static func request(using controller: AuthorizationController) async throws -> Credential? {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName]
        do {
            guard case .appleID(let credential) = try await controller.performRequests([request]),
                  let data = credential.identityToken, let token = String(data: data, encoding: .utf8)
            else { throw APIError(status: nil, message: "Apple did not send a sign-in. Try again.") }
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
            return Credential(identityToken: token, displayName: name?.isEmpty == false ? name : nil)
        } catch let error as ASAuthorizationError where error.code == .canceled {
            return nil
        }
    }
}
