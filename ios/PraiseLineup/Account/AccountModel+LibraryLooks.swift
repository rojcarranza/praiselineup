import Domain
import Foundation

/// The looks of Mine, the catalog and the Songbook, kept with the account (issue #1270).
extension AccountModel {
    /// Keeps a library's look: it shows at once and, signed in, goes to the server so other devices follow. nil is the original look. A pick that
    /// cannot be sent now goes with the next `restore()`.
    func setLibraryLook(_ look: GroupLook?, for library: LookLibrary) async {
        store.pickLibraryLook(look, for: library)
        if isSignedIn { await sendLibraryLooks() }
    }

    /// One send at a time, each library's newest pick, until the server has them all. A pick the server does not take now waits for the next round
    /// and holds up no other library.
    func sendLibraryLooks() async {
        guard !sendingLibraryLooks else { return }
        sendingLibraryLooks = true
        defer { sendingLibraryLooks = false }
        var failed: Set<LookLibrary> = []
        while isSignedIn, let person = snapshot?.user.id, let send = store.libraryLooks.next(for: person, after: failed) {
            let path = "me/library-looks/\(send.library.rawValue)"
            do {
                if let icon = send.icon, let color = send.color {
                    try await api.run(.put, path, body: GroupLookBody(icon: icon, color: color))
                } else {
                    try await api.run(.delete, path)
                }
                store.libraryLookSent(send)
            } catch is SignInChanged {
                // Someone else may be signed in now, with picks of their own: the loop asks again who that is.
            } catch let error as APIError where error.isUnauthorized {
                signOut()
            } catch { failed.insert(send.library) }
        }
    }
}
