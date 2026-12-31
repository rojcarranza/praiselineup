import Domain
import SwiftUI

/// The three ways out of an account or a start (PLS-265), with the same words in Settings and on first run:
/// Sign out and Delete my account each ask what stays on this device, and Start over (nobody is signed in) erases it.
/// The words name the device the person holds, this iPad or this iPhone (PLS-612).
/// Sign out never touches a group's songs on the server. Delete removes the person there; a group where they are the only member goes with them.
/// Delete writes a failure into the page's binding, so the page that stays on screen shows it (`accountDeleteFailure`).
enum AccountExit {
    case signOut
    case delete(failure: Binding<String?>)
    case startOver
}

/// One of the three questions, attached to the row or button that asks it: iOS 27 opens a confirmation dialog as a popover from the view
/// it is attached to, so on a whole screen it pointed at the screen's middle and covered other rows (PLS-620); on its row it points there.
/// The delete failure alert stays on the page, not here: a failed delete that ends the session (a 401) removes the row before the alert could show.
struct AccountExitQuestion: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(SyncEngine.self) private var sync
    @Environment(Drafts.self) private var drafts: Drafts?
    let exit: AccountExit
    @Binding var isPresented: Bool

    private var waiting: Int { store.changesToSend }
    private var songs: String { String(localized: "\(store.ownSongCount) songs of your own") }
    /// What a person typed goes with them, also where its page is out of sight and Discard changes was never asked.
    private var unsaved: [String] {
        drafts?.held.isEmpty == false ? [String(localized: "What you typed and have not saved is lost.")] : []
    }
    private var signOutMessage: String {
        var parts = unsaved
        if waiting == 1 {
            parts.append(String(localized: "1 change is not sent yet and is lost if you sign out now."))
        } else if waiting > 1 {
            parts.append(String(localized: "\(waiting) changes are not sent yet and are lost if you sign out now."))
        }
        parts.append(
            String(
                localized:
                    "Keeping your songs leaves your own songs, setlist and settings here; every group's songs, dates and feed leave. Nothing is deleted from the server."
            ))
        if Payments.enabled { parts.append(String(localized: "Plus stays on this \(plDeviceName).")) }
        return parts.joined(separator: " ")
    }
    private var deleteMessage: String {
        var parts = unsaved
        parts.append(
            account.snapshot?.signedInWith == .google
                ? String(
                    localized: "This removes you, your posts and your notes from the server. Your Google account lists PraiseLineup until you remove it there.")
                : String(localized: "This removes you, your posts and your notes from the server and ends your Sign in with Apple link to this app."))
        parts.append(
            store.words.isBand
                ? String(
                    localized:
                        "Band songs and setlists stay with the band. Any group where you are the only member is deleted with its songs. Erasing this \(plDeviceName) also removes \(songs)."
                )
                : String(
                    localized:
                        "Church songs and setlists stay with the church. Any group where you are the only member is deleted with its songs. Erasing this \(plDeviceName) also removes \(songs)."
                ))
        if Payments.enabled { parts.append(String(localized: "Plus stays with your Apple Account and can be restored.")) }
        return parts.joined(separator: " ")
    }
    private var startOverMessage: String {
        var parts = unsaved + [String(localized: "This erases \(songs), your setlist and your settings from this \(plDeviceName) and shows Welcome.")]
        if Payments.enabled { parts.append(String(localized: "Plus comes back by itself if the App Store holds it.")) }
        return parts.joined(separator: " ")
    }

    @ViewBuilder func body(content: Content) -> some View {
        switch exit {
        case .signOut:
            content.confirmationDialog("Sign out?", isPresented: $isPresented, titleVisibility: .visible) {
                if waiting > 0 {
                    Button("Sync now") { Task { await sync.syncNow() } }.accessibilityIdentifier("sign-out-sync")
                }
                Button(waiting > 0 ? "Sign out anyway, keep my songs here" : "Sign out, keep my songs here") { Task { await account.signOut(.keepSongs) } }
                    .accessibilityIdentifier("sign-out-keep")
                Button("Sign out and erase this \(plDeviceName)", role: .destructive) { Task { await account.signOut(.erase) } }
                    .accessibilityIdentifier("sign-out-erase")
            } message: {
                Text(verbatim: signOutMessage)
            }
        case .delete(let failure):
            content.confirmationDialog("Delete your account?", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Delete and erase this \(plDeviceName)", role: .destructive) { delete(.erase, failure: failure) }.accessibilityIdentifier("delete-erase")
                Button("Delete but keep my songs here") { delete(.keepSongs, failure: failure) }.accessibilityIdentifier("delete-keep")
            } message: {
                // The server keeps no Google token, so there is no link to end there: the person removes the app from their Google account themselves.
                Text(verbatim: deleteMessage)
            }
        case .startOver:
            content.confirmationDialog("Start over?", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Erase this \(plDeviceName) and start over", role: .destructive) { store.wipe() }.accessibilityIdentifier("start-over-confirm")
            } message: {
                Text(verbatim: startOverMessage)
            }
        }
    }

    private func delete(_ leaving: LeaveChoice, failure: Binding<String?>) {
        Task { if !(await account.deleteAccount(leaving)) { failure.wrappedValue = account.failure } }
    }
}

extension View {
    /// Asks one of the three account questions from this view, which the question then opens beside and points at.
    func accountExitQuestion(_ exit: AccountExit, isPresented: Binding<Bool>) -> some View {
        modifier(AccountExitQuestion(exit: exit, isPresented: isPresented))
    }

    /// Shows a failed delete on the page that stays on screen, while the Delete question sits on its row:
    /// a failed delete that ends the session (a 401) removes that row, and the alert with it if it lived there.
    func accountDeleteFailure(_ failure: Binding<String?>) -> some View {
        alert("Could not delete your account", isPresented: Binding(get: { failure.wrappedValue != nil }, set: { if !$0 { failure.wrappedValue = nil } })) {
            Button("OK") {}
        } message: {
            Text(failure.wrappedValue ?? "")
        }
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
