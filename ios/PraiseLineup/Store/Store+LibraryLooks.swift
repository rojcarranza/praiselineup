import Domain
import Foundation

/// The icon and colour of Mine, the catalog and the Songbook (issue #1270). A group's own are in `Store+GroupLook`.
extension Store {
    var libraryLooks: LibraryLooks { contentState.libraryLooks }

    /// The look this person picked; nil while the library wears its original one.
    func pickedLook(of library: LookLibrary) -> GroupLook? { libraryLooks.look(of: library) }

    /// Keeps a pick on this device at once; signed in, it waits for `AccountModel.sendLibraryLooks`.
    func pickLibraryLook(_ look: GroupLook?, for library: LookLibrary) {
        mutate { $0.libraryLooks.pick(look, for: library, by: $0.account?.user.id) }
    }

    func libraryLookSent(_ send: LibraryLooks.Send) { mutate { $0.libraryLooks.sent(send) } }

    /// The server's answer for the signed-in person, asked for when `libraryLooks.clock` was `asked`.
    func adoptLibraryLooks(from user: UserDTO, asked: Int) {
        var looks = libraryLooks
        looks.adopt(user.libraryLooks, asked: asked, for: user.id)
        keep(looks)
    }

    func libraryLooksSignedIn(_ user: UserDTO) {
        var looks = libraryLooks
        looks.signedIn(user.id, user.libraryLooks)
        keep(looks)
    }

    /// An account that is deleted takes its looks with it, also when the person's songs stay on this device.
    func forgetLibraryLooks() { mutate { $0.libraryLooks.clear() } }

    /// An answer that changes nothing writes nothing: the account is read each time the app opens.
    private func keep(_ looks: LibraryLooks) { if looks != libraryLooks { mutate { $0.libraryLooks = looks } } }
}
