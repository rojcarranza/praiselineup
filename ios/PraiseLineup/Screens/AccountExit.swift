import Domain
import SwiftUI

/// The three ways out of an account or a start (PLS-265), with the same words in Settings and on first run:
/// Sign out and Delete my account each ask what stays on this device, and Start over (nobody is signed in) erases it.
/// The words name the device the person holds, this iPad or this iPhone (PLS-612).
/// Sign out never touches a group's songs on the server. Delete removes the person there; a group where they are the only member goes with them.
/// A delete that failed is told over whatever page is up (`accountFailures`), as is any request whose page the end of the sign-in closed.
enum AccountExit {
    case signOut, delete, startOver
}

/// One of the three questions, attached to the row or button that asks it: iOS 27 opens a confirmation dialog as a popover from the view
/// it is attached to, so on a whole screen it pointed at the screen's middle and covered other rows (PLS-620); on its row it points there.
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
        case .delete:
            content.confirmationDialog("Delete your account?", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Delete and erase this \(plDeviceName)", role: .destructive) { Task { await account.deleteAccount(.erase) } }
                    .accessibilityIdentifier("delete-erase")
                Button("Delete but keep my songs here") { Task { await account.deleteAccount(.keepSongs) } }.accessibilityIdentifier("delete-keep")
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
}

extension View {
    /// Asks one of the three account questions from this view, which the question then opens beside and points at.
    func accountExitQuestion(_ exit: AccountExit, isPresented: Binding<Bool>) -> some View {
        modifier(AccountExitQuestion(exit: exit, isPresented: isPresented))
    }

    /// Says that the account was not deleted, a sign-in not linked to it, or what another request did not do, on the root view: a request
    /// refused because the sign-in ended (a 401) signs the person out, which closes the page that asked, and an alert of its own with it.
    /// `waits` holds them back, as during a set, and each waits for the ones before it.
    func accountFailures(_ account: AccountModel, waits: @escaping () -> Bool) -> some View {
        failureAlert("Could not delete your account", account, \.deleteFailure, message: { $0 }, waits: waits)
            .failureAlert(
                "Could not link the sign-in", account, \.linkFailure, message: { $0 }, waits: { waits() || account.deleteFailure != nil }
            )
            .failureAlert(
                account.endedRequest?.title ?? "", account, \.endedRequest, message: { _ in String(localized: "Your sign-in has ended. Sign in again.") },
                waits: { waits() || account.deleteFailure != nil || account.linkFailure != nil })
    }

    private func failureAlert<Failure>(
        _ title: LocalizedStringKey, _ account: AccountModel, _ failure: ReferenceWritableKeyPath<AccountModel, Failure?>,
        message: @escaping (Failure) -> String, waits: @escaping () -> Bool
    ) -> some View {
        alert(
            title,
            isPresented: Binding(
                get: { account[keyPath: failure] != nil && !waits() },
                set: {
                    guard !$0, !waits() else { return }
                    account[keyPath: failure] = nil
                    account.failure = nil
                })
        ) {
            Button("OK") {}
        } message: {
            Text(account[keyPath: failure].map(message) ?? "")
        }
    }
}

extension AccountModel.EndedRequest {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .saveName: "Could not save your name"
        case .removePhoto: "Could not remove your photo"
        case .leave: "Could not leave the group"
        case .calendarLink: "Could not change the calendar link"
        case .join: "Could not join the group"
        case .create: "Could not create the group"
        case .openGroup: "Could not open your group"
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
