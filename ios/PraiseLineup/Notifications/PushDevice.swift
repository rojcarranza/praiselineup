import Foundation

/// What the server knows of this phone's push registration, as one value: the phone's token, the muted kinds, whether anyone is
/// signed in, and whether a register or an unregister is on its way. `after(_:)` is the only function that moves it: it returns the next
/// value and the calls the caller must make, in order. `PushModel` holds the value and runs the calls.
///
/// - noToken: Apple has not given this phone a token yet.
/// - unsent: there is a token, and the server has not been told (or nobody is signed in to tell it).
/// - sending: one register is on its way; a change made meanwhile goes after it, never beside it.
/// - sent: the server holds this token with these muted kinds.
/// - failed: the last register did not get through; it goes again when the app comes back or something changes.
/// - removing: a sign-out's unregister is on its way, or queued until the phone is online. It keeps the old session in memory only.
struct PushDevice: Equatable {
    enum Phase: Equatable { case noToken, unsent, sending, sent, failed, removing }

    /// The unregister a sign-out leaves behind: the old person's session is the only thing the server accepts it with.
    struct Removal: Equatable {
        var token: String
        var session: String
        /// A request is on its way; false means it is queued for the next time the app is active or something changes.
        var inFlight: Bool
    }

    enum Event: Equatable {
        case token(String)
        case mutesChanged([String])
        case signedIn
        /// Signed out by the person with a live session: the server is told to stop pushing here.
        case signedOut(session: String?)
        /// The server ended the session, or deleted the account: there is no session left to unregister with.
        case sessionGone
        case appActive
        case putDone(token: String, muted: [String])
        case putFailed(token: String, muted: [String])
        case deleteDone
        /// `retry`: the server was not reached (offline or an error on its side); false when it answered, so trying again cannot help.
        case deleteFailed(retry: Bool)
    }

    enum Call: Equatable {
        case put(token: String, muted: [String])
        case delete(token: String, session: String)
    }

    private(set) var phase: Phase = .noToken
    private(set) var token: String?
    private(set) var muted: [String]
    private(set) var signedIn = false
    private(set) var removal: Removal?

    init(muted: [String] = []) { self.muted = muted }

    func after(_ event: Event) -> (PushDevice, [Call]) {
        var next = self
        let calls = next.move(event)
        return (next, calls)
    }

    private mutating func move(_ event: Event) -> [Call] {
        switch event {
        case .token(let new):
            guard new != token else { return [] }
            token = new
            return changed()
        case .mutesChanged(let new):
            guard new != muted else { return [] }
            muted = new
            return changed()
        case .signedIn:
            guard !signedIn else { return [] }
            signedIn = true
            return changed()
        case .signedOut(let session):
            let wasSignedIn = signedIn
            signedIn = false
            if wasSignedIn, let token, let session { removal = Removal(token: token, session: session, inFlight: false) }
            return settle()
        case .sessionGone:
            signedIn = false
            return settle()
        case .appActive:
            if phase == .failed { phase = .unsent }
            return settle()
        case .putDone(let sentToken, let sentMuted):
            guard phase == .sending else { return [] }
            phase = sentToken == token && sentMuted == muted ? .sent : .unsent
            return settle()
        case .putFailed(let sentToken, let sentMuted):
            guard phase == .sending else { return [] }
            phase = sentToken == token && sentMuted == muted ? .failed : .unsent
            return settle()
        case .deleteDone:
            guard removal?.inFlight == true else { return [] }
            removal = nil
            if phase == .removing { phase = .unsent }
            return settle()
        case .deleteFailed(let retry):
            guard removal?.inFlight == true else { return [] }
            if retry, !signedIn {
                removal?.inFlight = false
                return []
            }
            removal = nil
            if phase == .removing { phase = .unsent }
            return settle()
        }
    }

    /// The token, the muted kinds or the sign-in changed: whatever the server holds is out of date.
    private mutating func changed() -> [Call] {
        if phase == .sent || phase == .failed { phase = .unsent }
        return settle()
    }

    /// Decides the next call from the facts. Never starts a register beside another register or beside an unregister.
    private mutating func settle() -> [Call] {
        if phase == .sending { return [] }
        if var pending = removal {
            if signedIn {
                // A new sign-in registers this token for the new person, which replaces the old row: a queued unregister is moot.
                if pending.inFlight {
                    phase = .removing
                    return []
                }
                removal = nil
                if phase == .removing { phase = .unsent }
            } else if pending.inFlight {
                phase = .removing
                return []
            } else {
                pending.inFlight = true
                removal = pending
                phase = .removing
                return [.delete(token: pending.token, session: pending.session)]
            }
        }
        guard let token else {
            phase = .noToken
            return []
        }
        guard signedIn else {
            phase = .unsent
            return []
        }
        if phase == .sent || phase == .failed { return [] }
        phase = .sending
        return [.put(token: token, muted: muted)]
    }
}
