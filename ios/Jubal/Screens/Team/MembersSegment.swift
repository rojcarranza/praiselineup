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
        VStack(spacing: JBSpace.s7) {
            JBListGroup(header: String(localized: "\(people.count) members"), footer: footer, inset: false) {
                ForEach(Array(people.enumerated()), id: \.offset) { _, person in
                    let subtitle = person.name == store.me.name ? "\(person.role) · You" : person.role
                    JBListRow(title: person.name, subtitle: subtitle) {
                        if store.isBlocked(person.name) {
                            JBButton(title: "Unblock", variant: .secondary, size: .sm) { store.setBlocked(false, person.name) }
                        } else {
                            JBAvatar(name: person.name, size: 32)
                        }
                    }
                }
            }
            PeopleWithoutAppSection()
            JBListGroup(inset: false) {
                Button { showingRoles = true } label: {
                    JBListRow(title: "Roles", subtitle: store.parts.joined(separator: ", "), accessory: .chevron)
                }
                .buttonStyle(JBRowPressStyle()).accessibilityIdentifier("members-roles")
            }
            if let link = account.inviteLink, store.isLeader {
                JBListGroup(inset: false) {
                    ShareLink(item: link) { JBListRow(title: "Share invite link", accessory: .chevron) }.buttonStyle(JBRowPressStyle())
                }
            }
            if store.isSynced {
                JBButton(title: "Leave \(store.churchName)", variant: .plain, full: true) { leaving = true }
                    .tint(JBColor.danger).foregroundStyle(JBColor.danger).accessibilityIdentifier("leave-group")
            }
            if store.isLeader, !store.reportedPosts.isEmpty {
                JBListGroup(header: "Reported posts", footer: "Reported posts leave the feed until you decide.", inset: false) {
                    ForEach(store.reportedPosts) { post in
                        JBListRow(title: post.body, subtitle: "\(post.author) · \(post.kind.title)") {
                            HStack(spacing: JBSpace.s3) {
                                JBButton(title: "Keep", variant: .secondary, size: .sm) { store.dismissReport(post.id) }
                                JBButton(title: "Remove", variant: .destructive, size: .sm) { store.remove(post.id) }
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
