import Domain
import SwiftUI

/// A person's own name as the Profile page and the Add your name prompt take it (PLS-569): trimmed, 1 to 80 characters, and it may match
/// another member's name. The server cuts a longer one to 80 as well.
enum ProfileName {
    static let limit = 80
    static func clean(_ raw: String) -> String { raw.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension DraftKey {
    /// One draft for both places that ask for the name, so what was typed at one is there at the other.
    fileprivate static let profileName = DraftKey(.form("profile name"))
}

/// The name field and its Save, shared by the Profile page and the Add your name prompt.
private struct ProfileNameForm: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(\.draft) private var kept
    /// Runs once the server has taken the new name.
    var saved: () -> Void = {}
    @Drafted("name") private var name = ""
    @State private var held = false
    @FocusState private var focused: Bool

    private var trimmed: String { ProfileName.clean(name) }
    /// Save is off while the name is empty or already the name this person has.
    private var canSave: Bool { !trimmed.isEmpty && trimmed != store.me.name && !account.busy }

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            PLTextField(
                label: "Name", placeholder: String(localized: "Your name"), text: $name, helper: "Everyone in your groups sees this name.",
                error: held ? WordFilter.nameMessage : nil
            )
            .textContentType(.name).submitLabel(.done).autocorrectionDisabled()
            .accessibilityIdentifier("profile-name")
            .onChange(of: name) { _, new in
                held = false
                if new.count > ProfileName.limit { name = String(new.prefix(ProfileName.limit)) }
            }
            .onSubmit { if canSave { save() } }
            if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger).accessibilityIdentifier("profile-failure") }
            PLButton(title: "Save name", size: .lg, full: true, action: save)
                .disabled(!canSave)
                .accessibilityIdentifier("save-profile-name")
        }
        .onAppear {
            // The server's default "Member" is no name to start from: the field is empty until the person types theirs.
            _name.open(store.needsName ? "" : store.me.name)
            account.failure = nil
        }
    }

    private func save() {
        guard !WordFilter.isFiltered(trimmed) else {
            held = true
            return
        }
        Task {
            guard await account.rename(to: trimmed) else { return }
            kept?.done()
            saved()
        }
    }
}

/// Settings > Profile: the person's photo and the one name every group shows.
struct ProfileScreen: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: PLSpace.s7) {
                ProfilePhotoSection().padding(.top, PLSpace.s5)
                PLListGroup {
                    ProfileNameForm().keepsDraft(.profileName).padding(PLSpace.s6)
                }
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .scrollDismissesKeyboard(.interactively)
        .plScreenBackground(takesTyping: true)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Asked once before joining or starting a group, while the name is still the server's "Member".
struct AddYourNameSheet: View {
    @Environment(AccountModel.self) private var account

    var body: some View {
        PLSheetContent(
            title: "Add your name", onClose: { account.answerName(false) },
            content: {
                VStack(alignment: .leading, spacing: PLSpace.s5) {
                    Text("Your group sees this name on dates, in the feed and on the member list.").plText(.callout, color: PLColor.textSecondary)
                    ProfileNameForm(saved: { account.answerName(true) }).keepsDraft(.profileName)
                }
            },
            footer: {
                EmptyView()
            })
    }
}

extension View {
    /// Shows the Add your name question while a join or a start waits on it.
    func asksForName(_ account: AccountModel) -> some View {
        let close: (Bool) -> Void = { if !$0, account.askingName { account.answerName(false) } }
        return plSheet(
            isPresented: Binding(get: { account.askingName }, set: close), detent: .large, takesTyping: true,
            smokeOpen: account.showNameQuestion, content: { AddYourNameSheet() })
    }
}
