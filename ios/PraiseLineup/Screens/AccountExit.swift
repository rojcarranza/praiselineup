import SwiftUI

/// The three ways out of an account or a start (PLS-265), with the same words in Settings and on first run:
/// Sign out and Delete my account each ask what stays on this iPhone, and Start over (nobody is signed in) erases it.
/// Sign out and Delete never touch a group's songs on the server; Delete removes the person there.
struct AccountExitDialogs: ViewModifier {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(SyncEngine.self) private var sync
    @Binding var signingOut: Bool
    @Binding var deleting: Bool
    @Binding var startingOver: Bool
    @State private var problem: String?

    private var waiting: Int { store.waitingChangeCount }
    private var songs: String { store.ownSongCount == 1 ? "1 song of your own" : "\(store.ownSongCount) songs of your own" }

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Sign out?", isPresented: $signingOut, titleVisibility: .visible) {
                if waiting > 0 {
                    Button("Sync now") { Task { await sync.syncNow() } }.accessibilityIdentifier("sign-out-sync")
                }
                Button(waiting > 0 ? "Sign out anyway, keep my songs here" : "Sign out, keep my songs here") { Task { await account.signOut(.keepSongs) } }
                    .accessibilityIdentifier("sign-out-keep")
                Button("Sign out and erase this iPhone", role: .destructive) { Task { await account.signOut(.erase) } }
                    .accessibilityIdentifier("sign-out-erase")
            } message: {
                Text((waiting > 0 ? (waiting == 1 ? "1 change is not sent yet and is lost" : "\(waiting) changes are not sent yet and are lost") + " if you sign out now. " : "") + "Keeping your songs leaves your own songs, setlist and settings here; every group's songs, dates and feed leave. Nothing is deleted from the server.\(Payments.enabled ? " Plus stays on this iPhone." : "")")
            }
            .confirmationDialog("Delete your account?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete and erase this iPhone", role: .destructive) { delete(.erase) }.accessibilityIdentifier("delete-erase")
                Button("Delete but keep my songs here") { delete(.keepSongs) }.accessibilityIdentifier("delete-keep")
            } message: {
                // The server keeps no Google token, so there is no link to end there: the person removes the app from their Google account themselves.
                let removed = account.snapshot?.signedInWith == .google
                    ? "This removes you, your posts and your notes from the server. Your Google account lists PraiseLineup until you remove it there."
                    : "This removes you, your posts and your notes from the server and ends your Sign in with Apple link to this app."
                Text("\(removed) \(store.words.nounTitle) songs and setlists stay with the \(store.words.noun). Erasing this iPhone also removes \(songs).\(Payments.enabled ? " Plus stays with your Apple Account and can be restored." : "")")
            }
            .confirmationDialog("Start over?", isPresented: $startingOver, titleVisibility: .visible) {
                Button("Erase this iPhone and start over", role: .destructive) { store.wipe() }.accessibilityIdentifier("start-over-confirm")
            } message: {
                Text("This erases \(songs), your setlist and your settings from this iPhone and shows Welcome.\(Payments.enabled ? " Plus comes back by itself if the App Store holds it." : "")")
            }
            .alert("Could not delete your account", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
    }

    private func delete(_ leaving: LeaveChoice) {
        Task { if !(await account.deleteAccount(leaving)) { problem = account.failure } }
    }
}

extension View {
    func accountExitDialogs(signingOut: Binding<Bool>, deleting: Binding<Bool>, startingOver: Binding<Bool> = .constant(false)) -> some View {
        modifier(AccountExitDialogs(signingOut: signingOut, deleting: deleting, startingOver: startingOver))
    }
}

/// Asks the app to open first run from inside it (How will you play? for a Just me player), as Practice and Groups do.
private struct OpenFirstRunKey: EnvironmentKey { static let defaultValue: @MainActor (FirstRunStep) -> Void = { _ in } }

extension EnvironmentValues {
    var openFirstRun: @MainActor (FirstRunStep) -> Void {
        get { self[OpenFirstRunKey.self] }
        set { self[OpenFirstRunKey.self] = newValue }
    }
}
