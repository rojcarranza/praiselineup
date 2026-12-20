import AuthenticationServices
import SwiftUI

/// The one way in for every place that signs in (PLS-172): Welcome, Join, Create a church, Start your band, Settings' Restore
/// purchase and the Plus sheet. A page keeps a request, shows it with `.signInSheet(_:)` and awaits `signIn(_:_:)` where it needs
/// an account. The sheet offers Sign in with Apple first and Sign in with Google under it; it stays up while Apple's or Google's
/// own page is open and goes away once the person is signed in.
@MainActor @Observable
final class SignInRequest {
    fileprivate(set) var isPresented = false
    private var waiting: CheckedContinuation<Bool, Never>?
    /// "I already have an account": a sign-in the server does not know makes no account and says so.
    fileprivate(set) var existingOnly = false

    /// Google is offered when this build has a Google client id. A test run (`-plTestSignIn`) offers both, each through the test server's sign-in.
    static var offersGoogle: Bool { !GoogleSignIn.buildClientID.isEmpty || testSignIn != nil }

    /// A test launch's sign-in through the test server's sign-in instead of Apple's sheet: an id and a name. Set once at start-up (`AppDependencies`).
    nonisolated(unsafe) static var testSignIn: (id: String, name: String?)?

    /// True once the person is signed in; false when they closed the sheet or the sign-in failed (the account model says why).
    /// Already signed in, it returns at once. A build with no Google client id opens Apple's sheet straight away.
    func signIn(_ account: AccountModel, _ authorization: AuthorizationController, existingOnly: Bool = false) async -> Bool {
        if account.isSignedIn { return true }
        self.existingOnly = existingOnly
        guard Self.offersGoogle else { return await Self.apple(account, authorization, existingOnly: existingOnly) }
        waiting?.resume(returning: false)
        return await withCheckedContinuation { continuation in
            waiting = continuation
            isPresented = true
        }
    }

    /// Shows the sheet with nothing waiting for its answer, for the Mac smoke check.
    fileprivate func present() { isPresented = true }

    /// The sheet went away, signed in or closed: the page that asked carries on.
    fileprivate func finish(_ signedIn: Bool) {
        isPresented = false
        waiting?.resume(returning: signedIn)
        waiting = nil
    }

    /// Apple's sheet, then the server. A test run uses the test server's sign-in instead of Apple's sheet.
    static func apple(_ account: AccountModel, _ authorization: AuthorizationController, existingOnly: Bool = false) async -> Bool {
        if let test = SignInRequest.testSignIn {
            await account.signInForTest(id: test.id, name: test.name, provider: .apple, existingOnly: existingOnly)
        } else {
            do {
                guard let credential = try await AppleSignIn.request(using: authorization) else { return false }
                await account.signIn(
                    identityToken: credential.identityToken, displayName: credential.displayName, nonce: credential.nonce,
                    authorizationCode: credential.authorizationCode, existingOnly: existingOnly)
            } catch {
                account.failure = error.localizedDescription
                return false
            }
        }
        return account.failure == nil && account.snapshot != nil
    }

    /// Google's page in the system's web sign-in sheet, then the server. A test run uses the test server's sign-in instead.
    static func google(_ account: AccountModel, _ web: WebAuthenticationSession, existingOnly: Bool = false) async -> Bool {
        if let test = SignInRequest.testSignIn {
            await account.signInForTest(id: test.id, name: test.name, provider: .google, existingOnly: existingOnly)
        } else {
            let clientID = GoogleSignIn.buildClientID
            do {
                let credential = try await GoogleSignIn.request(clientID: clientID) { url in
                    try await web.authenticate(
                        using: url, callback: .customScheme(GoogleSignIn.callbackScheme(clientID: clientID)), additionalHeaderFields: [:])
                }
                guard let credential else { return false }
                await account.signIn(google: credential, existingOnly: existingOnly)
            } catch {
                account.failure = error.localizedDescription
                return false
            }
        }
        return account.failure == nil && account.snapshot != nil
    }
}

extension SignInRequest {
    /// Apple's sheet, then the server adds that sign-in to the account that is signed in (Settings, Sign-ins).
    static func linkApple(_ account: AccountModel, _ authorization: AuthorizationController) async {
        account.failure = nil
        if let test = SignInRequest.testSignIn {
            await account.linkForTest(id: test.id, provider: .apple)
        } else {
            do {
                guard let credential = try await AppleSignIn.request(using: authorization) else { return }
                await account.link(apple: credential)
            } catch { account.failure = error.localizedDescription }
        }
    }

    /// Google's page, then the server adds that sign-in to the account that is signed in.
    static func linkGoogle(_ account: AccountModel, _ web: WebAuthenticationSession) async {
        account.failure = nil
        if let test = SignInRequest.testSignIn {
            await account.linkForTest(id: test.id, provider: .google)
        } else {
            let clientID = GoogleSignIn.buildClientID
            do {
                let credential = try await GoogleSignIn.request(clientID: clientID) { url in
                    try await web.authenticate(
                        using: url, callback: .customScheme(GoogleSignIn.callbackScheme(clientID: clientID)), additionalHeaderFields: [:])
                }
                guard let credential else { return }
                await account.link(google: credential)
            } catch { account.failure = error.localizedDescription }
        }
    }
}

extension View {
    /// Shows the sign-in sheet while `request` asks for it. Closing the sheet answers the request with no sign-in.
    func signInSheet(_ request: SignInRequest) -> some View { modifier(SignInSheetPresenter(request: request)) }
}

/// At the accessibility text sizes the sheet's words alone fill its short height and hide both buttons, so there it opens at full height,
/// with Sign in with Apple in view and Sign in with Google a scroll below.
private struct SignInSheetPresenter: ViewModifier {
    let request: SignInRequest
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.plSheet(
            isPresented: Binding(get: { request.isPresented }, set: { if !$0 { request.finish(false) } }),
            detent: textSize.isAccessibilitySize ? .large : .auto, smokeOpen: request.present
        ) {
            SignInSheet(request: request)
        }
    }
}

private struct SignInSheet: View {
    let request: SignInRequest
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    @Environment(\.webAuthenticationSession) private var webAuthentication
    /// Apple's or Google's page is open: both buttons wait.
    @State private var working = false

    var body: some View {
        PLSheetContent(title: "Sign in", onClose: { request.finish(false) }) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                // Apple and Google sign-ins are separate accounts on the server, so the sheet says so before the person picks one.
                Text(
                    "Use the same sign-in on each of your devices. An Apple sign-in and a Google sign-in are separate accounts until you link them in Settings."
                )
                .plText(.callout, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: PLSpace.s4) {
                    AppleButton { go(.apple) }.accessibilityIdentifier("sign-in-apple")
                    GoogleButton { go(.google) }.accessibilityIdentifier("sign-in-google")
                }
                .disabled(working || account.busy)
                if let failure = account.failure {
                    Text(failure).plText(.subhead, color: PLColor.danger).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("sign-in-failure")
                }
            }
        }
        .accessibilityIdentifier("sign-in-sheet")
        .onAppear { account.failure = nil }
    }

    private func go(_ provider: SignInProvider) {
        Task {
            working = true
            defer { working = false }
            let signedIn =
                switch provider {
                case .apple: await SignInRequest.apple(account, authorization, existingOnly: request.existingOnly)
                case .google: await SignInRequest.google(account, webAuthentication, existingOnly: request.existingOnly)
                }
            if signedIn { request.finish(true) }
        }
    }
}

/// Apple's own look for a Sign in with Apple button drawn by the app: the Apple logo and the words, black on a light
/// screen and white on a dark one, in the system font.
private struct AppleButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let dark = scheme == .dark
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo").font(.system(size: 19, weight: .medium)).accessibilityHidden(true)
                Text("Sign in with Apple").font(.system(.body, weight: .semibold))
            }
            .foregroundStyle(dark ? .black : .white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(dark ? .white : .black, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: true))
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Google's own look for its sign-in button: Google's "G" and the words, on white with a grey edge on a light screen and on
/// near-black with a lighter edge on a dark one (Google's sign-in branding guidelines).
private struct GoogleButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let dark = scheme == .dark
        Button(action: action) {
            HStack(spacing: 10) {
                Image("GoogleG").resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                Text("Sign in with Google").font(.system(.body, weight: .medium))
            }
            .foregroundStyle(dark ? Color(red: 0xE3 / 255, green: 0xE3 / 255, blue: 0xE3 / 255) : Color(red: 0x1F / 255, green: 0x1F / 255, blue: 0x1F / 255))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(dark ? Color(red: 0x13 / 255, green: 0x13 / 255, blue: 0x14 / 255) : .white, in: Capsule())
            .overlay(
                Capsule().strokeBorder(
                    dark ? Color(red: 0x8E / 255, green: 0x91 / 255, blue: 0x8F / 255) : Color(red: 0x74 / 255, green: 0x77 / 255, blue: 0x75 / 255),
                    lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PLPressStyle(dims: true))
        .opacity(enabled ? 1 : 0.4)
    }
}
