import Foundation

/// A page a person can ask first run for: from Practice, Groups or Settings, and from a launch route.
public enum FirstRunStep: Hashable, Sendable { case welcome, choose, join, create, band }

/// First run as one value: which page is up and the one way out of it (PLS-374, machine 4). RootView holds it, the screens send it
/// events, and `handle` is the only place a page changes. It replaces eight values that used to pick the page between three files,
/// one combination of which had no way out.
///
/// A person who makes a group and then fails to load it stays on `.made`, which retries the load; it never offers Create again.
public struct FirstRunFlow: Equatable, Sendable {
    public enum Entry: Equatable, Sendable {
        /// Nothing is set up on this phone: Welcome is the root and Back walks toward it.
        case newInstall
        /// Opened from inside the app (a Just me player, or Settings): Back on the first page closes it.
        case fromApp
    }

    public enum Page: Equatable, Sendable {
        /// First run is not showing.
        case closed
        case welcome
        case choose
        /// Just me asks what the person plays, on a new install only.
        case instrument
        /// The code in the field; empty until a link or the person fills it.
        case join(code: String)
        case create(GroupKind)
        /// The server made this group and this phone has not loaded it yet: Try again loads it, and no second group is made.
        case made(UUID)
        /// The group is loaded and its invite is on screen.
        case invite(UUID)

        /// A page a person types into, which a late sign-out must not wipe.
        public var isCreateOrJoin: Bool {
            switch self {
            case .create, .join: true
            default: false
            }
        }
    }

    public enum Event: Equatable, Sendable {
        /// The app opened. `route` is a launch route's page, `identity` whether the phone knows who the person is, `signedIn` whether it holds a sign-in.
        case launched(route: FirstRunStep?, identity: Bool, signedIn: Bool)
        case opened(FirstRunStep)
        case back
        case chose(FirstRunStep)
        case justMe
        /// A tapped invite link, with its code.
        case inviteLink(String)
        case signedIn(hasGroups: Bool)
        /// The phone no longer knows who the person is. `signedIn` whether it still holds a sign-in (a person who left their last group).
        case signedOut(signedIn: Bool)
        case groupMade(UUID)
        case groupLoaded
        case loadFailed
        /// A group is open now (`id`): a join worked, or sign-in or the launch refresh found the person's groups. A made page for that group
        /// is done (the group is open, so Try again has nothing to load); a made page for another group keeps its retry.
        case joined(UUID)
        /// Done on the invite.
        case done
    }

    public enum Effect: Equatable, Sendable {
        case startJustMe
    }

    public private(set) var page: Page = .closed
    public private(set) var entry: Entry = .newInstall
    /// An invite code from a tapped link that the Join page has not been left with yet. Back from Join, and first run closing, clear it.
    public private(set) var waitingCode: String?

    public init() {}

    /// The flow at launch, with a launch route and a link that opened the app, if any.
    public init(route: FirstRunStep?, identity: Bool, signedIn: Bool, inviteCode: String? = nil) {
        _ = handle(.launched(route: route, identity: identity, signedIn: signedIn))
        if let inviteCode { _ = handle(.inviteLink(inviteCode)) }
    }

    public var isOpen: Bool { page != .closed }

    @discardableResult
    public mutating func handle(_ event: Event) -> [Effect] {
        let effects = apply(event)
        if page == .closed { waitingCode = nil }
        return effects
    }

    private mutating func apply(_ event: Event) -> [Effect] {
        switch event {
        case .launched(let route, let identity, let signedIn):
            entry = .newInstall
            if identity { page = .closed } else if let route { page = self.page(for: route) } else { page = home(signedIn: signedIn) }
        case .opened(let step):
            entry = .fromApp
            page = self.page(for: step)
        case .back:
            switch page {
            case .choose, .create, .made: page = entry == .fromApp ? .closed : (page == .choose ? .welcome : .choose)
            case .instrument: page = .choose
            case .join:
                waitingCode = nil
                page = entry == .fromApp ? .closed : .welcome
            case .closed, .welcome, .invite: break
            }
        case .chose(let step):
            if page != .closed { page = self.page(for: step) }
        case .justMe:
            if page == .instrument || entry == .fromApp {
                page = .closed
                return [.startJustMe]
            }
            if page == .choose { page = .instrument }
        case .inviteLink(let code):
            waitingCode = code
            switch page {
            case .closed:
                entry = .fromApp
                page = .join(code: code)
            case .welcome, .choose, .join: page = .join(code: code)
            case .instrument, .create, .made, .invite: break
            }
        case .signedIn(let hasGroups):
            switch page {
            case .welcome, .choose, .join, .create:
                if hasGroups { page = .closed } else if case .create = page {} else { page = .choose }
            default: break
            }
        case .signedOut(let signedIn):
            // A person still signed in who is typing on Create or Join (their last group went away on the server) keeps the page and what they typed.
            entry = .newInstall
            if signedIn, page.isCreateOrJoin { break }
            page = home(signedIn: signedIn)
        case .groupMade(let id):
            page = .made(id)
        case .groupLoaded:
            if case .made(let id) = page { page = .invite(id) }
        case .loadFailed:
            break
        case .joined(let id):
            switch page {
            case .welcome, .choose, .join: page = .closed
            case .made(let made) where made == id: page = .invite(id)
            case .closed, .instrument, .create, .made, .invite: break
            }
        case .done:
            if case .invite = page {
                if let code = waitingCode {
                    entry = .fromApp
                    page = .join(code: code)
                } else {
                    page = .closed
                }
            }
        }
        return []
    }

    private func page(for step: FirstRunStep) -> Page {
        switch step {
        case .welcome: .welcome
        case .choose: .choose
        case .join: .join(code: waitingCode ?? "")
        case .create: .create(.church)
        case .band: .create(.band)
        }
    }

    /// Where a person with nothing open starts: Join when a link is waiting, Choose once signed in, otherwise Welcome.
    private func home(signedIn: Bool) -> Page {
        if let waitingCode { return .join(code: waitingCode) }
        return signedIn ? .choose : .welcome
    }
}
