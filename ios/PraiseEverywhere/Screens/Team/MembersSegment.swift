import SwiftUI

/// Members (design TeamScreen; the server's list once signed in): everyone on the team with their role, the invite code in the footer, and the people
/// this person has blocked, who can be unblocked here.
struct MembersSegment: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var leaving = false
    @State private var showingRoles = false

    /// The code in the footer: the signed-in team's live code for a leader, nothing for a member, the sample's before sign-in.
    private var footer: String? {
        guard let snapshot = store.account, snapshot.church != nil else { return "Invite with a link or the code \(SampleTeam.inviteCode)." }
        return snapshot.inviteCode.map { "Invite with a link or the code \(InviteCode.format($0))." }
    }

    var body: some View {
        let people = store.people
        VStack(spacing: PESpace.s7) {
            PEListGroup(header: "\(people.count) member\(people.count == 1 ? "" : "s")", footer: footer, inset: false) {
                ForEach(Array(people.enumerated()), id: \.offset) { _, person in
                    let subtitle = person.name == store.me.name ? "\(person.role) · You" : person.role
                    PEListRow(title: person.name, subtitle: subtitle) {
                        if store.isBlocked(person.name) {
                            PEButton(title: "Unblock", variant: .secondary, size: .sm) { store.setBlocked(false, person.name) }
                        } else {
                            PEAvatar(name: person.name, size: 32)
                        }
                    }
                }
            }
            PeopleWithoutAppSection()
            PEListGroup(inset: false) {
                Button { showingRoles = true } label: {
                    PEListRow(title: "Roles", subtitle: store.parts.joined(separator: ", "), accessory: .chevron)
                }
                .buttonStyle(PERowPressStyle()).accessibilityIdentifier("members-roles")
            }
            if let link = account.inviteLink, store.isLeader {
                PEListGroup(inset: false) {
                    ShareLink(item: link) { PEListRow(title: "Share invite link", accessory: .chevron) }.buttonStyle(PERowPressStyle())
                }
            }
            if store.isSynced {
                PEButton(title: "Leave \(store.churchName)", variant: .plain, full: true) { leaving = true }
                    .tint(PEColor.danger).foregroundStyle(PEColor.danger).accessibilityIdentifier("leave-group")
            }
            if store.isLeader, !store.reportedPosts.isEmpty {
                PEListGroup(header: "Reported posts", footer: "Reported posts leave the feed until you decide.", inset: false) {
                    ForEach(store.reportedPosts) { post in
                        PEListRow(title: post.body, subtitle: "\(post.author) · \(post.kind.title)") {
                            HStack(spacing: PESpace.s3) {
                                PEButton(title: "Keep", variant: .secondary, size: .sm) { store.dismissReport(post.id) }
                                PEButton(title: "Remove", variant: .destructive, size: .sm) { store.remove(post.id) }
                            }
                        }
                    }
                }
            }
        }
        .peSheet(isPresented: $showingRoles, detent: .large, takesTyping: store.isLeader) {
            PartsListSheet(readOnly: !store.isLeader, onClose: { showingRoles = false })
        }
        .peSheet(isPresented: $leaving) { LeaveGroupSheet { leaving = false } }
    }
}
