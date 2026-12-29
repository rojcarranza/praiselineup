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
///
/// A register's answer counts only for the sign-in it was sent for. Every sign-out stays owed its unregister until one lands or a
/// later register takes the token over, because a register that is slow or lost leaves the server's row with an earlier person.
/// Until then the server may not end that sign-in either: it takes an unregister only with a sign-in it still accepts.
struct PushDevice: Equatable {
    enum Phase: Equatable { case noToken, unsent, sending, sent, failed, removing }

    /// The unregister a sign-out leaves behind: the old person's session is the only thing the server accepts it with.
    struct Removal: Equatable {
        var token: String
        var session: String
        /// Which sign-in on this phone it ends, counted as `signIns`.
        var signIn: Int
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
        /// No unregister is owed with this old session any more: the server may end it.
        case endSession(String)
    }

    private(set) var phase: Phase = .noToken
    private(set) var token: String?
    private(set) var muted: [String]
    private(set) var signedIn = false
    private(set) var removals: [Removal] = []
    private var signIns = 0
    /// The sign-in the register on its way was sent for.
    private var sendingFor = 0

    /// `token`: the one an earlier launch of the app kept, for a phone opened while somebody is signed in.
    init(muted: [String] = [], token: String? = nil) {
        self.muted = muted
        self.token = token
        phase = token == nil ? .noToken : .unsent
    }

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
            signIns += 1
            return changed()
        case .signedOut(let session):
            let wasSignedIn = signedIn
            signedIn = false
            guard let session else { return settle() }
            guard wasSignedIn, let token else { return settle() + [.endSession(session)] }
            removals.append(Removal(token: token, session: session, signIn: signIns, inFlight: false))
            return settle()
        case .sessionGone:
            signedIn = false
            return settle()
        case .appActive:
            if phase == .failed { phase = .unsent }
            return settle()
        case .putDone(let sentToken, let sentMuted):
            guard phase == .sending else { return [] }
            // The token's row is now that sign-in's person's, so nobody else's unregister is owed for it.
            let takenOver = removals.filter { $0.token == sentToken && $0.signIn != sendingFor }
            removals.removeAll(where: takenOver.contains)
            phase = isCurrent(sentToken, sentMuted) ? .sent : .unsent
            return settle() + takenOver.map { .endSession($0.session) }
        case .putFailed(let sentToken, let sentMuted):
            guard phase == .sending else { return [] }
            phase = isCurrent(sentToken, sentMuted) ? .failed : .unsent
            return settle()
        case .deleteDone:
            guard let sent = removals.firstIndex(where: \.inFlight) else { return [] }
            let landed = removals.remove(at: sent)
            return settle() + [.endSession(landed.session)]
        case .deleteFailed(let retry):
            guard let sent = removals.firstIndex(where: \.inFlight) else { return [] }
            guard retry else {
                let refused = removals.remove(at: sent)
                return settle() + [.endSession(refused.session)]
            }
            removals[sent].inFlight = false
            // Signed out, it waits for the app or a change; signed in, the register goes instead.
            return signedIn ? settle() : []
        }
    }

    private func isCurrent(_ sentToken: String, _ sentMuted: [String]) -> Bool {
        sentToken == token && sentMuted == muted && sendingFor == signIns
    }

    /// The token, the muted kinds or the sign-in changed: whatever the server holds is out of date.
    private mutating func changed() -> [Call] {
        if phase == .sent || phase == .failed { phase = .unsent }
        return settle()
    }

    /// Decides the next call from the facts. Never starts a register beside another register or beside an unregister.
    private mutating func settle() -> [Call] {
        if phase == .sending { return [] }
        if removals.contains(where: \.inFlight) {
            phase = .removing
            return []
        }
        // While somebody is signed in the register goes instead: it moves the token to them. The newest sign-out goes first:
        // the server's row is most likely theirs.
        if !signedIn, let next = removals.indices.last {
            removals[next].inFlight = true
            phase = .removing
            return [.delete(token: removals[next].token, session: removals[next].session)]
        }
        if phase == .removing { phase = .unsent }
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
        sendingFor = signIns
        return [.put(token: token, muted: muted)]
    }
}
