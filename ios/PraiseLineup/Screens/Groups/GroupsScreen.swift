import SwiftUI

/// The fourth tab for a person in two or more groups (PRD 7.3 screen 32): their groups, and ways to play with others.
struct GroupsTab: View {
    var onGroups: (FirstRunStep) -> Void
    /// Where a group's page lives when the shell holds it, as the iPad sidebar does. Without it the page is pushed on this tab's own stack.
    var onOpenGroup: ((UUID) -> Void)?

    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(PushModel.self) private var push
    @State private var path: [UUID] = []

    private func show(_ id: UUID) {
        if let onOpenGroup { onOpenGroup(id) } else { path = [id] }
    }

    var body: some View {
        NavigationStack(path: $path) {
            GroupsScreen(
                onOpen: { id in
                    store.open(group: id)
                    show(id)
                    Task { await account.refresh() }
                }, onGroups: onGroups
            )
            .navigationDestination(for: UUID.self) { _ in TeamScreen() }
        }
        // A tapped report push: the root view opened its group, so show that group's page, which takes the push to Members.
        .onChange(of: push.page, initial: true) { _, page in
            guard page == .reports, path.isEmpty, let id = store.account?.church?.id else { return }
            show(id)
        }
        // A Getting started step asked for Members while the list was showing: open the open group's page, which takes the request.
        // Left set, the next group page opened in that launch, whichever group, would open on Members unasked.
        .onChange(of: store.pendingMembers, initial: true) { _, asked in
            guard asked, path.isEmpty, let id = store.account?.church?.id else { return }
            show(id)
        }
        // The page shows whichever group is open, so it stays open when another group opens (a report push for that group lands on it)
        // and closes when no group is open.
        .onChange(of: store.account?.church?.id) { _, id in if id == nil { path = [] } }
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
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                PLListGroup(inset: false) {
                    ForEach(store.groups) { group in
                        PLListRow(
                            look: store.look(of: group.id), title: group.church.name, subtitle: group.summary,
                            accessory: .chevron
                        ) { onOpen(group.id) }
                        .contextMenu { Button("Icon and color", systemImage: "paintpalette") { changingLook = LookTarget(id: group.id) } }
                        .accessibilityIdentifier("group-\(group.id)")
                        .accessibilityAction(named: "Icon and color") { changingLook = LookTarget(id: group.id) }
                    }
                }
                PlayWithOthersCard(onGroups: onGroups)
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .plScreenBackground()
        .navigationTitle("Groups")
        .plSheet(
            item: $changingLook, detent: .large, smokeItems: store.groups.prefix(1).map { LookTarget(id: $0.id) }
        ) { target in
            GroupLookSheet(groupID: target.id) { changingLook = nil }
        }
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
        PLSheetContent(title: String(localized: "Leave \(name)?"), onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLListGroup(inset: false) {
                    PLListRow(icon: "music-2", title: "Your own songs stay yours")
                    if isLast {
                        PLListRow(icon: "calendar", tile: .dawn, title: "Its songs, dates and feed are deleted")
                    } else {
                        PLListRow(
                            icon: "users",
                            title: store.words.isBand
                                ? String(localized: "Songs you added stay with the band") : String(localized: "Songs you added stay with the church"),
                            subtitle: "They remain its copies.")
                        PLListRow(icon: "calendar", tile: .dawn, title: String(localized: "Its songs, dates and feed leave this \(plDeviceWord)"))
                    }
                }
                if isLast {
                    Text(
                        store.words.isBand
                            ? String(localized: "You are the last person in this band. Leaving deletes it for good.")
                            : String(localized: "You are the last person in this church. Leaving deletes it for good.")
                    ).plText(.subhead, color: PLColor.textSecondary)
                } else if mustHandOver {
                    Text(
                        store.words.isBand
                            ? String(localized: "You are the band's only admin. Hand it to another member first, from Settings, then leave.")
                            : String(localized: "You are the church's only admin. Hand it to another member first, from Settings, then leave.")
                    ).plText(.subhead, color: PLColor.textSecondary)
                } else {
                    Text("Join again any time with a new code.").plText(.subhead, color: PLColor.textSecondary)
                }
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            VStack(spacing: PLSpace.s3) {
                PLButton(
                    title: mustHandOver ? "Hand over first" : isLast ? "Delete and leave" : "Leave", variant: mustHandOver ? .secondary : .destructive,
                    size: .lg, full: true
                ) {
                    if mustHandOver {
                        onClose()
                        return
                    }
                    Task { if await account.leaveChurch() { onClose() } }
                }
                .disabled(account.busy).accessibilityIdentifier("leave-confirm")
                PLButton(title: "Close", variant: .plain, full: true, action: onClose)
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
        // A blocked group answers no members read, so a phone that never held its list lets the server's leave answer decide.
        if account.church?.blocked == true, account.members.isEmpty { return .leave }
        return account.members.contains { $0.role == .churchAdmin && $0.userID != account.user.id } ? .leave : .handOverFirst
    }
}
