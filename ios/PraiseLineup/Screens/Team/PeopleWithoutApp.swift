import Domain
import SwiftUI

extension PersonDTO: Identifiable {}

/// Members' "Not on the app yet" section (PLS-85): the people a leader schedules who have no app, an Invite for each, and Add a person.
/// They show in the assign chips and on the Schedule by name. Nobody is told in the app: they have none.
struct PeopleWithoutAppSection: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var adding = false
    @State private var editing: PersonDTO?

    var body: some View {
        let people = store.peopleWithoutApp
        if store.isSynced, store.isLeader || !people.isEmpty {
            PLListGroup(
                header: "Not on the app yet",
                footer: store.isLeader ? "They show when you assign a role. Invite them, and when they join their dates move to them." : nil, inset: false
            ) {
                ForEach(people) { person in
                    PLListRow(title: person.displayName, subtitle: "Not on the app") {
                        if store.isLeader {
                            HStack(spacing: PLSpace.s3) {
                                if let link = account.inviteLink {
                                    ShareLink(item: link, message: Text("Join \(store.churchName) on PraiseLineup.")) {
                                        Text("Invite").font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textPrimary)
                                            .padding(.horizontal, 12).frame(minHeight: 32).background(PLColor.surfaceSunken, in: Capsule())
                                            .frame(minHeight: PLLayout.hitMin).contentShape(Capsule())
                                    }
                                    .accessibilityLabel("Invite \(person.displayName)")
                                }
                                PLIconButton(icon: "pencil", size: 36, label: String(localized: "Edit \(person.displayName)")) { editing = person }
                            }
                        }
                    }
                    .accessibilityIdentifier("person-\(person.displayName)")
                }
                if store.isLeader {
                    Button {
                        adding = true
                    } label: {
                        PLListRow(title: "Add a person", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("add-person")
                }
            }
            .plForm(isPresented: $adding, draft: store.draftKey(.form("new person")), takesTyping: true) { AddPersonSheet(done: $0) }
            .plForm(
                item: $editing, draft: { store.draftKey(.form("person \($0.id)")) }, detent: .large, takesTyping: true,
                smokeItems: Array(store.peopleWithoutApp.prefix(1)), content: { EditPersonSheet(person: $0, done: $1) })
        }
    }
}

private struct AddPersonSheet: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @Drafted("name") private var name = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: "Add a person", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(
                    label: "Name", placeholder: group.words.isBand ? "Such as Maya on keys" : "Such as Maya Jansen", text: $name,
                    helper: "For someone who plays or sings but does not use the app. You can put them on any role, and they are not told in the app."
                )
                .autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier("person-name")
                if !trimmed.isEmpty, group.isOpen(in: store), !store.canAddPerson(trimmed) {
                    Text("Someone here already has that name.").plText(.subhead, color: PLColor.danger)
                }
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            PLButton(title: "Add", size: .lg, full: true) {
                Task { if await group.ask(in: store, { await account.addPerson(named: trimmed) }) { done() } }
            }
            .disabled(!store.canAddPerson(trimmed) || account.busy).accessibilityIdentifier("add-person-confirm")
        }
        .onAppear { account.failure = nil }
    }
}

/// Rename a person, link them to a member who has joined, or remove them from dates still to start (past and started dates keep their name).
private struct EditPersonSheet: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    let person: PersonDTO
    let done: () -> Void
    @Drafted("name") private var name = ""
    @Drafted("picked") private var picked: MemberDTO? = nil

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Members nobody is linked to yet; the server allows one person per member.
    private func unlinked(in group: FormGroup) -> [MemberDTO] {
        let linked = store.linkedPersonAccounts
        return group.members(in: store).filter { !linked.contains($0.userID) }
    }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        let members = unlinked(in: group)
        return PLSheetContent(title: person.displayName, onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    PLTextField(label: "Name", placeholder: person.displayName, text: $name).autocorrectionDisabled().submitLabel(.done)
                        .accessibilityIdentifier("person-rename")
                    PLButton(title: "Save name", variant: .secondary, size: .sm) {
                        Task { if await group.ask(in: store, { await account.rename(person, to: trimmed) }) { done() } }
                    }
                    .disabled(trimmed.isEmpty || trimmed == person.displayName || !store.canAddPerson(trimmed, excluding: person.displayName) || account.busy)
                }
                if !members.isEmpty {
                    VStack(alignment: .leading, spacing: PLSpace.s4) {
                        Text("Joined already? Link them to their member. Every date they have moves to the member.").plText(
                            .subhead, color: PLColor.textSecondary)
                        PLListGroup(inset: false) {
                            ForEach(members, id: \.userID) { member in
                                PLListRow(title: member.displayName, accessory: picked == member ? .check : .none, action: { picked = member })
                            }
                        }
                        if let picked {
                            PLButton(title: String(localized: "Link to \(picked.displayName)"), variant: .tinted, size: .sm) {
                                Task { if await group.ask(in: store, { await account.link(person, to: picked) }) { done() } }
                            }
                            .disabled(account.busy).accessibilityIdentifier("link-person")
                        }
                    }
                }
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            PLButton(title: "Remove from coming dates", variant: .destructive, full: true) {
                Task { if await group.ask(in: store, { await account.remove(person) }) { done() } }
            }
            .disabled(account.busy).accessibilityIdentifier("remove-person")
        }
        .onAppear {
            _name.open(person.displayName)
            account.failure = nil
        }
    }
}
