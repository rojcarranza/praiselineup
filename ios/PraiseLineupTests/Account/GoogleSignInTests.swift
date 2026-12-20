// `GoogleSignInTests` covers the request Google's page gets (the app's client id, `openid profile`, PKCE and the
// nonce's hash), the code traded for Google's token, and a closed or refused page; `AccountTests` covers
// `POST /auth/google` and the device keeping which sign-in it used. `FirstRunUITests` picks Google in the sign-in
// sheet against a local server and reads Settings' Signed in with Google, and `AccessibilityAuditTests` audits the
// sheet in light, dark and at accessibility XL, skipping the text-clipped check as Welcome and Join do, and reads its
// words and buttons whole from pictures at the largest text size, where the sheet opens at full height.

import AuthenticationServices
import XCTest

@testable import PraiseLineup

/// Intent (PLS-172, the ask "be able to login using google account"): the app signs in with Google through Google's own page,
/// with PKCE in place of a secret, asks for the person's Google id and name only, and hands the server Google's ID token with
/// the nonce it was made with. Google's answers below are in the shapes Google's OAuth 2.0 endpoints document for an iOS client;
/// the client id is a stand-in of the same shape, since the real one is kept out of the repository.
@MainActor
final class GoogleSignInTests: XCTestCase {
    private let clientID = "1234567890-abcdefghijklmnopqrstuvwxyz012345.apps.googleusercontent.com"
    private let idToken =
        "eyJhbGciOiJSUzI1NiIsImtpZCI6IjFlNTJhNDJiIiwidHlwIjoiSldUIn0.eyJpc3MiOiJodHRwczovL2FjY291bnRzLmdvb2dsZS5jb20ifQ.c2ln"  // baseline:allow-secret

    private func query(_ url: URL) -> [String: String] {
        Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }
    private func form(_ r: URLRequest) -> [String: String] {
        Dictionary(
            uniqueKeysWithValues: String(decoding: r.httpBody ?? Data(), as: UTF8.self).split(separator: "&").map { p in
                let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
                return (kv[0], kv[1].removingPercentEncoding ?? kv[1])
            })
    }
    /// Google's page coming back signed in, as it does for an iOS client: the code, the state it was given, and the scopes granted.
    private func signedIn(_ url: URL) -> URL {
        let state = query(url)["state"]!
        return URL(
            string:
                "com.googleusercontent.apps.1234567890-abcdefghijklmnopqrstuvwxyz012345:/oauthredirect?state=\(state)&code=4/0AVMBsJh-example&scope=profile%20openid%20https://www.googleapis.com/auth/userinfo.profile&authuser=0&prompt=consent"
        )!
    }
    /// Google's token answer to the code: an access token the app does not use, and the ID token it sends on.
    private var granted: Data {
        let body =
            #"{"access_token":"ya29.a0AeDClZ-example","expires_in":3599,"#  // baseline:allow-secret
            + #""scope":"openid https://www.googleapis.com/auth/userinfo.profile","token_type":"Bearer","id_token":"\#(idToken)"}"#
        return Data(body.utf8)
    }

    func testSigningInAsksForTheIdAndNameOnlyWithPKCEAndANonceAndReturnsGooglesToken() async throws {
        var asked: URL?
        var sent: [URLRequest] = []
        let credential = try await GoogleSignIn.request(
            clientID: clientID,
            authenticate: { url in
                asked = url
                return self.signedIn(url)
            },
            transport: { r in
                sent.append(r)
                return (self.granted, 200)
            })

        let page = try XCTUnwrap(asked)
        XCTAssertEqual(page.host, "accounts.google.com")
        XCTAssertEqual(page.path, "/o/oauth2/v2/auth")
        let q = query(page)
        XCTAssertEqual(q["client_id"], clientID)
        XCTAssertEqual(q["response_type"], "code")
        XCTAssertEqual(
            q["redirect_uri"], "com.googleusercontent.apps.1234567890-abcdefghijklmnopqrstuvwxyz012345:/oauthredirect",
            "an iOS client's sign-in comes back to its client id written backwards")
        XCTAssertEqual(q["scope"], "openid profile", "no email address is asked for")
        XCTAssertEqual(q["code_challenge_method"], "S256")

        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent[0].url?.absoluteString, "https://oauth2.googleapis.com/token")
        let exchange = form(sent[0])
        XCTAssertEqual(exchange["grant_type"], "authorization_code")
        XCTAssertEqual(exchange["code"], "4/0AVMBsJh-example")
        XCTAssertEqual(exchange["redirect_uri"], q["redirect_uri"])
        XCTAssertEqual(exchange["client_id"], clientID)
        XCTAssertNil(exchange["client_secret"], "nothing secret ships in the app")
        XCTAssertEqual(q["code_challenge"], SpotifyPKCE.challenge(for: try XCTUnwrap(exchange["code_verifier"])), "the verifier proves the app that asked")

        let got = try XCTUnwrap(credential)
        XCTAssertEqual(got.idToken, idToken)
        XCTAssertEqual(q["nonce"], AppleSignIn.hashedNonce(got.nonce), "Google's token carries the SHA-256 of the string the server is sent, as Apple's does")
    }

    func testClosingGooglesPageOrSayingNoIsNoSignInAndNoError() async throws {
        var exchanged = false
        let closed = try await GoogleSignIn.request(
            clientID: clientID, authenticate: { _ in throw ASWebAuthenticationSessionError(.canceledLogin) },
            transport: { _ in
                exchanged = true
                return (self.granted, 200)
            })
        XCTAssertNil(closed)
        let refused = try await GoogleSignIn.request(
            clientID: clientID,
            authenticate: { url in
                URL(
                    string:
                        "com.googleusercontent.apps.1234567890-abcdefghijklmnopqrstuvwxyz012345:/oauthredirect?error=access_denied&state=\(self.query(url)["state"]!)"
                )!
            },
            transport: { _ in
                exchanged = true
                return (self.granted, 200)
            })
        XCTAssertNil(refused)
        XCTAssertFalse(exchanged, "nothing goes to Google's token address")
    }

    func testAnAnswerForAnotherSignInARefusedCodeOrNoNetworkSaysSoInWords() async {
        func failure(_ authenticate: GoogleSignIn.Authenticate, _ transport: @escaping GoogleSignIn.Transport) async -> String? {
            do {
                _ = try await GoogleSignIn.request(clientID: clientID, authenticate: authenticate, transport: transport)
                return nil
            } catch { return error.localizedDescription }
        }
        let otherState = await failure(
            { _ in
                URL(string: "com.googleusercontent.apps.1234567890-abcdefghijklmnopqrstuvwxyz012345:/oauthredirect?state=another&code=4/0AVMBsJh-example")!
            }, { _ in (self.granted, 200) })
        XCTAssertEqual(otherState, "Google did not send a sign-in. Try again.")
        let refusedCode = await failure({ self.signedIn($0) }, { _ in (Data(#"{"error":"invalid_grant","error_description":"Bad Request"}"#.utf8), 400) })
        XCTAssertEqual(refusedCode, "Google did not accept the sign-in. Try again.")
        let offline = await failure({ self.signedIn($0) }, { _ in throw URLError(.notConnectedToInternet) })
        XCTAssertEqual(offline, "Could not reach Google. Check your connection and try again.")
    }
}
