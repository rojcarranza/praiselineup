import SwiftUI

/// Members (design TeamScreen; the server's list once signed in): everyone on the team with their role, the invite code in the footer, and the people
/// this person has blocked, who can be unblocked here.
struct MembersSegment: View {
    /// The leader's review list of reported posts, every open report the server holds for the group, which a tapped report push scrolls to.
    static let reviewList = "reported-posts"

    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var leaving = false
    @State private var showingRoles = false

    /// The code in the footer: the signed-in team's live code for a leader, nothing for a member, the sample's before sign-in.
    private var footer: String? {
        guard let snapshot = store.account, snapshot.church != nil else { return String(localized: "Invite with a link or the code \(SampleTeam.inviteCode).") }
        return snapshot.inviteCode.map { String(localized: "Invite with a link or the code \(InviteCode.format($0)).") }
    }

    var body: some View {
        let people = store.people
        VStack(spacing: PLSpace.s7) {
            PLListGroup(header: String(localized: "\(people.count) members"), footer: footer, inset: false) {
                ForEach(Array(people.enumerated()), id: \.offset) { _, person in
                    let subtitle = person.name == store.me.name ? "\(plRoleText(person.role)) · \(String(localized: "You"))" : plRoleText(person.role)
                    PLListRow(title: person.name, subtitle: subtitle) {
                        if store.isBlocked(person.name) {
                            PLButton(title: "Unblock", variant: .secondary, size: .sm) { store.setBlocked(false, person.name) }
                        } else {
                            PLAvatar(name: person.name, size: 32)
                        }
                    }
                }
            }
            PeopleWithoutAppSection()
            PLListGroup(inset: false) {
                Button { showingRoles = true } label: {
                    PLListRow(title: "Roles", subtitle: store.parts.map(plLocalizedString).joined(separator: ", "), accessory: .chevron)
                }
                .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("members-roles")
            }
            if let link = account.inviteLink, store.isLeader {
                PLListGroup(inset: false) {
                    ShareLink(item: link) { PLListRow(title: "Share invite link", accessory: .chevron) }.buttonStyle(PLRowPressStyle())
                }
            }
            if store.isSynced {
                PLButton(title: String(localized: "Leave \(store.churchName)"), variant: .plain, full: true) { leaving = true }
                    .tint(PLColor.danger).foregroundStyle(PLColor.danger).accessibilityIdentifier("leave-group")
            }
            if store.isLeader, !store.reportedPosts.isEmpty {
                PLListGroup(header: "Reported posts", footer: "The person who reported a post no longer sees it. Keep leaves it in the feed; Remove deletes it for everyone.", inset: false) {
                    ForEach(store.reportedPosts) { post in
                        PLListRow(title: post.body, subtitle: "\(post.author) · \(post.kind.title)") {
                            HStack(spacing: PLSpace.s3) {
                                PLButton(title: "Keep", variant: .secondary, size: .sm) { store.dismissReport(post.id) }
                                PLButton(title: "Remove", variant: .destructive, size: .sm) { store.remove(post.id) }
                            }
                        }
                    }
                }
                .id(Self.reviewList)
            }
        }
        .plSheet(isPresented: $showingRoles, detent: .large, takesTyping: store.isLeader) {
            PartsListSheet(readOnly: !store.isLeader, onClose: { showingRoles = false })
        }
        .plSheet(isPresented: $leaving) { LeaveGroupSheet { leaving = false } }
    }
}
