import Domain
import SwiftUI

extension Store {
    /// The draft on something of the open group.
    func draftKey(_ thing: DraftKey.Thing) -> DraftKey { DraftKey(thing, in: account?.church?.id) }

    /// The draft on a song, or on something of it: in the group that holds the song, which need not be the open one.
    func draftKey(_ thing: DraftKey.Thing, onSong id: String) -> DraftKey {
        DraftKey(thing, in: song(id)?.own == true ? nil : parkedGroup(holdingSong: id) ?? account?.church?.id)
    }
}

extension View {
    /// This page shows the app's draft on `key`, and while it is on screen every way of leaving it asks first (`LeaveGate`).
    func showsDraft(_ key: DraftKey) -> some View { modifier(DraftPage(key: key)) }

    /// The same for a page that asks no question on its way out, as its words are there again when it opens.
    func keepsDraft(_ key: DraftKey) -> some View { modifier(DraftPage(key: key, asks: false)) }
}

private struct DraftPage: ViewModifier {
    let key: DraftKey
    var asks = true
    @Environment(Drafts.self) private var drafts: Drafts?
    @Environment(LeaveGate.self) private var gate: LeaveGate?
    @State private var page = OpenPage()

    func body(content: Content) -> some View {
        let draft = page.draft(key, of: drafts)
        content
            .environment(\.draft, draft)
            .onAppear { if asks { gate?.shows(draft, on: ObjectIdentifier(page)) } }
            .onDisappear { gate?.shows(nil, on: ObjectIdentifier(page)) }
    }
}

/// Keeps the draft a page opened with for as long as the page lives: its group can change under it, and a draft that is done makes way for a
/// new one.
@MainActor private final class OpenPage {
    private var opened: Draft?

    func draft(_ key: DraftKey, of drafts: Drafts?) -> Draft? {
        if opened == nil { opened = drafts?.draft(key) }
        return opened
    }
}
