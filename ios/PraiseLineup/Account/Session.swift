import Domain
import Foundation

/// Who is signed in on this phone and which group is open, as one value (PLS-374, machine 5; PLS-399). It replaces what `account`, the
/// sign-in token, `justMe` and a missing group used to say between them, and gives the two states nothing named: the groups being
/// read, and a session the server ended.
///
/// `SavedState` holds the value and `SavedState.move(_:)` is the only thing that writes it; `after(_:)` is the pure step.
/// The cases carry the person's id (the rest of who they are lives in `AccountSnapshot`).
enum Session: Codable, Equatable {
    /// Nobody is signed in: first run, or Just me.
    case signedOut
    /// Signed in; the server's list of the person's groups has not been read, or the read failed. First run waits here and retries:
    /// it never asks "How will you play?" or offers Create, since the person may already have groups.
    case loadingGroups(user: UUID)
    /// Signed in and the server says the person has no group.
    case noGroups(user: UUID)
    case inGroup(user: UUID, open: UUID)
    /// The server ended the session (it ran out, or the account is gone). The person's groups stay on the phone, hidden and parked
    /// under them, until the same person signs in again.
    case ended(user: UUID)

    enum Event: Equatable {
        /// A sign-in was answered. The groups are not read yet.
        case signedIn(user: UUID)
        /// The server's list of groups was read.
        case groupsRead(hasGroups: Bool)
        /// The server's answer about the person, and the group that is open for them now (nil: none).
        case account(user: UUID, open: UUID?)
        /// The server no longer lists the open group for this person.
        case lostOpenGroup
        /// The server ended the session.
        case ended
        /// The person signed out, or deleted their account.
        case signedOut
    }

    /// The person signed in now; nil when nobody is.
    var user: UUID? {
        switch self {
        case .signedOut, .ended: nil
        case .loadingGroups(let user), .noGroups(let user), .inGroup(let user, _): user
        }
    }

    /// The person the phone keeps things for: also one whose sign-in the server ended, until somebody else signs in.
    var person: UUID? { if case .ended(let user) = self { user } else { user } }

    /// Whether a person is signed in: the one answer for the app, analytics, diagnostics and push.
    var isSignedIn: Bool { user != nil }

    var openGroup: UUID? {
        if case .inGroup(_, let open) = self { open } else { nil }
    }

    /// The session as a store saved before this value held it says it: an account with a group is in it, one without has none.
    static func derived(from account: AccountSnapshot?) -> Session {
        guard let account else { return .signedOut }
        return account.church.map { .inGroup(user: account.user.id, open: $0.id) } ?? .noGroups(user: account.user.id)
    }

    /// What first run is told when the session moves from `old` to this: a group opened, or a person's sign-in went and the phone no longer knows who they are.
    func firstRunEvents(since old: Session, identity: Bool) -> [FirstRunFlow.Event] {
        var events: [FirstRunFlow.Event] = []
        if let open = openGroup, open != old.openGroup { events.append(.joined(open)) }
        if !isSignedIn, old.isSignedIn, !identity { events.append(.signedOut(signedIn: false)) }
        return events
    }

    func after(_ event: Event) -> Session {
        switch event {
        case .signedIn(let user):
            return .loadingGroups(user: user)
        case .groupsRead(let hasGroups):
            switch self {
            case .loadingGroups(let user), .noGroups(let user): return hasGroups ? .loadingGroups(user: user) : .noGroups(user: user)
            default: return self
            }
        case .account(let user, let open):
            if let open { return .inGroup(user: user, open: open) }
            if case .loadingGroups = self { return .loadingGroups(user: user) }
            return .noGroups(user: user)
        case .lostOpenGroup:
            if let user { return .noGroups(user: user) }
            return self
        case .ended:
            if let user { return .ended(user: user) }
            return self
        case .signedOut:
            return .signedOut
        }
    }
}

/// A thread-safe copy of whether a person is signed in, for the senders that run off the main thread (analytics and diagnostics).
/// The app seeds it at launch and `RootView` follows it from `AccountModel.isSignedIn`, which reads the session; nothing else decides it, so a token the Keychain kept
/// across a reinstall sends nothing.
final class SessionMirror: @unchecked Sendable {
    static let shared = SessionMirror()
    private let lock = NSLock()
    private var value = false
    var isSignedIn: Bool { lock.withLock { value } }
    func set(_ signedIn: Bool) { lock.withLock { value = signedIn } }
}
