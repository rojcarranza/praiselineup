import SwiftUI

/// Members (design TeamScreen): everyone on the team with their role, the invite code in the footer, and the people
/// this person has blocked, who can be unblocked here.
struct MembersSegment: View {
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let people = store.people
        VStack(spacing: PESpace.s7) {
            PEListGroup(header: "\(people.count) members", footer: "Invite with a link or the code \(SampleTeam.inviteCode).", inset: false) {
                ForEach(people, id: \.name) { person in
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
    }
}
