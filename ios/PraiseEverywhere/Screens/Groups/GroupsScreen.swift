import SwiftUI

/// The fourth tab for a person in two or more groups (PRD 7.3 screen 32): their groups, and ways to play with others.
struct GroupsTab: View {
    var onGroups: (FirstRunStep) -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            GroupsScreen(onOpen: { id in
                store.open(group: id)
                path.append(id)
                Task { await account.refresh() }
            }, onGroups: onGroups)
            .navigationDestination(for: UUID.self) { _ in TeamScreen() }
        }
    }
}

struct GroupsScreen: View {
    var onOpen: (UUID) -> Void
    var onGroups: (FirstRunStep) -> Void

    @Environment(ChurchStore.self) private var store
    /// The group whose Icon and color sheet is open (PLS-89), from holding its row.
    @State private var changingLook: LookTarget?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                PEListGroup(inset: false) {
                    ForEach(store.groups) { group in
                        PEListRow(look: store.look(of: group.id), title: group.church.name, subtitle: group.summary,
                                  accessory: .chevron) { onOpen(group.id) }
                            .contextMenu { Button("Icon and color", systemImage: "paintpalette") { changingLook = LookTarget(id: group.id) } }
                            .accessibilityIdentifier("group-\(group.id)")
                            .accessibilityAction(named: "Icon and color") { changingLook = LookTarget(id: group.id) }
                    }
                }
                PECard(variant: .tint) {
                    VStack(alignment: .leading, spacing: PESpace.s4) {
                        Text("Play with others").peText(.headline)
                        Text("Joining is always free.").peText(.subhead, color: PEColor.textSecondary)
                        PEButton(title: "Start a band", variant: .tinted, full: true) { onGroups(.band) }
                        PEButton(title: "Create a church team", variant: .tinted, full: true) { onGroups(.create) }
                        PEButton(title: "Join with a code", variant: .plain, full: true) { onGroups(.join) }
                            .accessibilityIdentifier("groups-join")
                    }
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .peScreenBackground()
        .navigationTitle("Groups")
        .peSheet(item: $changingLook, detent: .large) { target in GroupLookSheet(groupID: target.id) { changingLook = nil } }
    }
}

/// A group picked for its Icon and color sheet.
struct LookTarget: Identifiable { var id: UUID }

/// Leave a group (PRD screen 33): what stays and what goes. The only leader hands the group over first.
struct LeaveGroupSheet: View {
    var onClose: () -> Void

    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account

    private var name: String { store.churchName }
    private var mustHandOver: Bool { LeaveRule.of(store.account) == .handOverFirst }
    private var isLast: Bool { LeaveRule.of(store.account) == .deletesGroup }

    var body: some View {
        PESheetContent(title: "Leave \(name)?", onClose: onClose) {
            VStack(alignment: .leading, spacing: PESpace.s5) {
                PEListGroup(inset: false) {
                    PEListRow(icon: "music-2", title: "Your own songs stay yours")
                    if isLast {
                        PEListRow(icon: "calendar", iconBg: PEColor.palette("dawn-500"), title: "Its songs, dates and feed are deleted")
                    } else {
                        PEListRow(icon: "users", title: "Songs you added stay with the \(store.words.noun)", subtitle: "They remain its copies.")
                        PEListRow(icon: "calendar", iconBg: PEColor.palette("dawn-500"), title: "Its songs, dates and feed leave this phone")
                    }
                }
                if isLast {
                    Text("You are the last person in this \(store.words.noun). Leaving deletes it for good.").peText(.subhead, color: PEColor.textSecondary)
                } else if mustHandOver {
                    Text("You are the \(store.words.isBand ? "band's" : "church's") only admin. Hand it to another member first, from Settings, then leave.").peText(.subhead, color: PEColor.textSecondary)
                } else {
                    Text("Join again any time with a new code.").peText(.subhead, color: PEColor.textSecondary)
                }
                if let failure = account.failure { Text(failure).peText(.subhead, color: PEColor.danger) }
            }
        } footer: {
            VStack(spacing: PESpace.s3) {
                PEButton(title: mustHandOver ? "Hand over first" : isLast ? "Delete and leave" : "Leave", variant: mustHandOver ? .secondary : .destructive, size: .lg, full: true) {
                    if mustHandOver { onClose(); return }
                    Task { if await account.leaveChurch() { onClose() } }
                }
                .disabled(account.busy).accessibilityIdentifier("leave-confirm")
                PEButton(title: "Close", variant: .plain, full: true, action: onClose)
            }
        }
        .onAppear { account.failure = nil }
    }
}

/// What leaving the open group means for this person. The last person may leave and the server then deletes the group with its songs;
/// the only church admin of a group that still has other people hands it over first.
enum LeaveRule: Equatable {
    case leave, handOverFirst, deletesGroup

    static func of(_ account: AccountSnapshot?) -> LeaveRule {
        guard let account, account.church != nil else { return .leave }
        // Only a list that holds this person alone says they are the last; a list not read yet says nothing.
        if account.members.count == 1, account.members[0].userID == account.user.id { return .deletesGroup }
        guard account.church?.role == .churchAdmin else { return .leave }
        return account.members.contains { $0.role == .churchAdmin && $0.userID != account.user.id } ? .leave : .handOverFirst
    }
}
