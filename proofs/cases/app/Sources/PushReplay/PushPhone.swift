import Foundation

@testable import PraiseLineup

/// The one phone: the app's own store, sign-in and push registration, joined as `AppDependencies` joins them and told of a sign-in, a launch and
/// a return to the app as `RootView` tells them.
@MainActor
final class PushPhone {
    private let folder: URL
    /// The sign-in the phone keeps while the app is closed.
    private let signIn = MemorySessionStorage()
    private let settings: UserDefaults
    private var store: Store, account: AccountModel
    private(set) var push: PushModel
    /// What the app has started and not finished: a sign-out waits for the calls before it.
    private var running = 0
    /// Started, and not reached by the main actor yet: the phone does not know of it.
    private var waiting = 0

    init(in folder: URL) {
        self.folder = folder
        settings = UserDefaults(suiteName: "push-\(UUID().uuidString)")!
        (store, account, push) = Self.app(at: folder, signIn, settings)
    }

    private static func app(at folder: URL, _ signIn: MemorySessionStorage, _ settings: UserDefaults) -> (Store, AccountModel, PushModel) {
        let store = Store(directory: folder)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PushServerLink.self]
        let account = AccountModel(
            store: store, storage: signIn, baseURL: URL(string: "https://push.invalid")!, session: URLSession(configuration: config))
        let push = PushModel(settings: NotificationSettings(defaults: settings), signedIn: account.isSignedIn)
        push.client = {
            var client = account.api
            let signIn = client.token()
            client.token = { signIn }
            return client
        }
        account.onSessionEnd = { [weak push] end in
            Task {
                switch end {
                case .signedOut(let session): await push?.handle(.signedOut(session: session))
                case .gone: await push?.handle(.sessionGone)
                }
            }
        }
        store.onWiped = { [weak push] in
            push?.settings.forget()
            Task { await push?.mutesChanged() }
        }
        return (store, account, push)
    }

    var person: String? { account.isSignedIn ? account.snapshot?.user.displayName : nil }
    var session: String? { signIn.token }

    private func start(_ work: @escaping @MainActor () async -> Void) {
        running += 1
        waiting += 1
        Task {
            waiting -= 1
            await work()
            running -= 1
        }
    }

    /// Returns once nothing moves any more, or only a held request is on its way and the app has taken in who is signed in.
    func rest() async {
        while running > 0, waiting > 0 || PushServer.now.held == nil || push.device.signedIn != account.isSignedIn {
            try? await Task.sleep(for: .microseconds(200))
        }
    }

    func make(_ change: String, _ value: String) async {
        let push = push
        let account = account
        switch change {
        case "token": start { await push.handle(.token(String(repeating: "ab", count: 32))) }
        case "in":
            await account.signInForTest(id: value, name: value)
            precondition(person == value, "\(value) could not sign in: \(account.failure ?? "")")
            start { await push.handle(.signedIn) }
        case "out": start { await account.signOut(.keepSongs) }
        case "erase": start { await account.signOut(.erase) }
        case "mute":
            push.settings.setMuted(NotificationKind(rawValue: value)!, true)
            start { await push.mutesChanged() }
        case "active": start { await push.handle(.appActive) }
        case "reopen":
            precondition(running == 0, "the app is closed only once nothing is on its way")
            (store, self.account, self.push) = Self.app(at: folder, signIn, settings)
            let opened = self.push
            let signedIn = self.account.isSignedIn
            start {
                if signedIn { await opened.handle(.signedIn) }
                await opened.handle(.appActive)
            }
        default: fatalError("no change is named \(change)")
        }
        await rest()
    }
}
