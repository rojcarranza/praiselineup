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
            if store.canEditEvents { CalendarLinkSection() }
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

/// The calendar link for the congregation (PLS-309): leaders and church admins share it, and church admins turn it on, make a new one or turn
/// it off. The church's events are the only thing the link carries: no songs, setlists, parts or names.
struct CalendarLinkSection: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var answer: AccountModel.CalendarLinkAnswer?
    @State private var confirming: Confirm?
    private enum Confirm: String, Identifiable { case renew, off; var id: String { rawValue } }

    private var isAdmin: Bool { store.state.account?.church?.role == .churchAdmin }

    var body: some View {
        PLListGroup(header: "Calendar link for the congregation", footer: footerText, inset: false) {
            switch answer {
            case .link(let url):
                ShareLink(item: url, message: Text("Add this link to your calendar app to see our church events.")) {
                    PLListRow(icon: "share", title: "Share the calendar link", accessory: .chevron)
                }
                .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("share-calendar-link")
                if isAdmin {
                    Button { confirming = .renew } label: { PLListRow(title: "Make a new link", subtitle: "The old link stops working", accessory: .chevron) }
                        .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("renew-calendar-link")
                    Button { confirming = .off } label: { PLListRow(title: "Turn off the link", accessory: .chevron) }
                        .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("turn-off-calendar-link")
                }
            case .absent where isAdmin:
                Button { Task { await makeLink() } } label: { PLListRow(title: "Turn on the calendar link", accessory: .chevron) }
                    .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("turn-on-calendar-link")
            case .absent:
                PLListRow(title: "No link yet", subtitle: "A church admin turns it on")
            case .unreachable:
                PLListRow(title: "Could not reach the server", subtitle: "Try again when you are online")
            case nil:
                PLListRow(title: "Loading the link…")
            }
        }
        .accessibilityIdentifier("calendar-link-section")
        .task { answer = await account.readCalendarLink() }
        .confirmationDialog(confirming == .off ? "Turn off the calendar link?" : "Make a new calendar link?", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                            titleVisibility: .visible) {
            if confirming == .off {
                Button("Turn off", role: .destructive) { Task { if await account.turnOffCalendarLink() { answer = AccountModel.CalendarLinkAnswer.absent } } }
            } else {
                Button("Make a new link", role: .destructive) { Task { await makeLink() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirming == .off ? "Calendars that added the link stop updating. You can turn it on again later." : "Calendars that added the old link stop updating. Share the new one.")
        }
    }

    /// Makes a link and shows it. A failed request keeps what the section showed, since the server still holds the old link (or none), and the
    /// footer says why.
    private func makeLink() async {
        let made = await account.makeCalendarLink()
        if case .link = made { answer = made }
    }

    private var footerText: String {
        if let failure = account.failure, answer != nil { return failure }
        return String(localized: "People who add the link see this church's events in their own calendar. It holds no songs, setlists, parts or names.")
    }
}
