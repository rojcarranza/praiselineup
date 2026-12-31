import Domain
import SwiftUI

/// Members (design TeamScreen; the server's list once signed in): everyone on the team with their role, the invite code in the footer, and the people
/// this person has blocked, who can be unblocked here.
struct MembersSegment: View {
    /// The leader's review list of reported posts, every open report the server holds for the group, which a tapped report push scrolls to.
    static let reviewList = "reported-posts"

    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(\.askBeforeLosingGroup) private var askBeforeLosingGroup
    @State private var leaving = false
    @State private var showingRoles = false

    /// The code in the footer: the signed-in team's live code for a leader, nothing for a member, the sample's before sign-in.
    private var footer: String? {
        guard let snapshot = store.account, snapshot.church != nil else { return String(localized: "Invite with a link or the code \(SampleTeam.inviteCode).") }
        return snapshot.inviteCode.map { String(localized: "Invite with a link or the code \(InviteCode.format($0)).") }
    }

    /// The group's songs close with it, so unsaved changes on one under this tab are asked about first. The only admin cannot leave yet.
    private func leave() {
        if LeaveRule.of(store.account) == .handOverFirst { leaving = true } else { askBeforeLosingGroup { leaving = true } }
    }

    var body: some View {
        let people = store.people
        VStack(spacing: PLSpace.s7) {
            PLListGroup(header: String(localized: "\(people.count) members"), footer: footer, inset: false) {
                // By account: of two members with one name, only this person reads You, and each blocks on their own (PLS-587).
                ForEach(people) { person in
                    let subtitle = person.key == store.me.key ? "\(plRoleText(person.role)) · \(String(localized: "You"))" : plRoleText(person.role)
                    PLListRow(title: person.name, subtitle: subtitle) {
                        if store.isBlocked(person.key) {
                            PLButton(title: "Unblock", variant: .secondary, size: .sm) { store.setBlocked(false, person.key) }
                        } else {
                            PLAvatar(name: person.name, userID: person.key.account, size: 32)
                        }
                    }
                }
            }
            PeopleWithoutAppSection()
            PLListGroup(inset: false) {
                Button {
                    showingRoles = true
                } label: {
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
                PLButton(title: String(localized: "Leave \(store.churchName)"), variant: .plain, full: true, action: leave)
                    .tint(PLColor.danger).foregroundStyle(PLColor.danger).accessibilityIdentifier("leave-group")
            }
            if store.isLeader, !store.reportedPosts.isEmpty {
                PLListGroup(
                    header: "Reported posts",
                    footer: "The person who reported a post no longer sees it. Keep leaves it in the feed; Remove deletes it for everyone.", inset: false
                ) {
                    ForEach(store.reportedPosts) { post in
                        PLListRow(title: post.body, subtitle: "\(store.authorName(of: post)) · \(post.kind.title)") {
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
        .plForm(isPresented: $showingRoles, draft: store.draftKey(.form("roles")), detent: .large, takesTyping: store.isLeader) {
            PartsListSheet(readOnly: !store.isLeader, onClose: $0)
        }
        .plSheet(isPresented: $leaving) { LeaveGroupSheet { leaving = false } }
    }
}

/// The calendar link for the congregation (PLS-309): leaders and church admins share it, and church admins turn it on, make a new one or turn
/// it off. The church's events are the only thing the link carries: no songs, setlists, parts or names.
struct CalendarLinkSection: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @State private var link = CongregationLink()
    @State private var confirming: Confirm?
    /// The change a church admin is asked to confirm, and the church it was asked for.
    private struct Confirm {
        let change: CongregationLink.Change
        let group: FormGroup
    }

    private var isAdmin: Bool { store.account?.church?.role == .churchAdmin }
    private var churchID: UUID? { store.account?.church?.id }

    var body: some View {
        PLListGroup(header: "Calendar link for the congregation", footer: footerText, inset: false) {
            switch link.shown {
            case .link, .linkUnchecked:
                if let url = link.url {
                    ShareLink(item: url, message: Text("Add this link to your calendar app to see our church events.")) {
                        PLListRow(icon: "share", title: "Share the calendar link", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("share-calendar-link")
                }
                if isAdmin {
                    Button {
                        confirming = Confirm(change: .renew, group: FormGroup(store))
                    } label: {
                        PLListRow(title: "Make a new link", subtitle: "The old link stops working", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("renew-calendar-link").disabled(link.isChanging)
                    Button {
                        confirming = Confirm(change: .turnOff, group: FormGroup(store))
                    } label: {
                        PLListRow(title: "Turn off the link", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("turn-off-calendar-link").disabled(link.isChanging)
                }
            case .absent where isAdmin:
                Button {
                    send(.changeTapped(.turnOn))
                } label: {
                    PLListRow(title: "Turn on the calendar link", accessory: .chevron)
                }
                .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("turn-on-calendar-link").disabled(link.isChanging)
            case .absent:
                PLListRow(title: "No link yet", subtitle: "A church admin turns it on")
            case .unreachable:
                Button {
                    send(.retryTapped)
                } label: {
                    PLListRow(title: "Could not reach the server", subtitle: "Try again when you are online", accessory: .chevron)
                }
                .buttonStyle(PLRowPressStyle()).accessibilityIdentifier("retry-calendar-link")
            case .loading, .changing:
                PLListRow(title: "Loading the link…")
            }
        }
        .accessibilityIdentifier("calendar-link-section")
        .task(id: churchID) {
            confirming = nil
            send(.opened(churchID))
        }
        .confirmationDialog(
            confirming?.change == .turnOff ? "Turn off the calendar link?" : "Make a new calendar link?",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible, presenting: confirming
        ) { asked in
            Button(asked.change == .turnOff ? "Turn off" : "Make a new link", role: .destructive) {
                asked.group.save(in: store) { send(.changeTapped(asked.change)) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { asked in
            Text(
                asked.change == .turnOff
                    ? "Calendars that added the link stop updating. You can turn it on again later."
                    : "Calendars that added the old link stop updating. Share the new one.")
        }
    }

    /// Gives the event to the one value that decides, then runs what it asks for and feeds each answer back.
    private func send(_ event: CongregationLink.Event) {
        for effect in link.handle(event) {
            Task { await run(effect) }
        }
    }

    private func run(_ effect: CongregationLink.Effect) async {
        // The account's calls go to the open church, which can have changed since the effect was made.
        guard effect.church == churchID else { return send(.opened(churchID)) }
        switch effect {
        case .read(_, let generation):
            switch await account.readCalendarLink() {
            case .link(let url): send(.readAnswered(generation: generation, url))
            case .absent: send(.readAnswered(generation: generation, nil))
            case .unreachable: send(.readFailed(generation: generation))
            }
        case .change(.turnOff, _, let generation):
            if await account.turnOffCalendarLink() {
                send(.changeAnswered(generation: generation, nil))
            } else {
                send(.changeFailed(generation: generation, words: failureWords))
            }
        case .change(_, _, let generation):
            if case .link(let url) = await account.makeCalendarLink() {
                send(.changeAnswered(generation: generation, url))
            } else {
                send(.changeFailed(generation: generation, words: failureWords))
            }
        }
    }

    /// The request's own words, taken the moment it ends; the shared account failure itself is never read by the footer.
    private var failureWords: String { account.failure ?? String(localized: "Could not reach the server") }

    private var footerText: String {
        if let failure = link.failure { return failure }
        if case .linkUnchecked = link.shown { return String(localized: "Could not check the link just now. It may still work.") }
        return String(localized: "People who add the link see this church's events in their own calendar. It holds no songs, setlists, parts or names.")
    }
}

/// Goes on at once, or asks the person first when leaving the open group would lose unsaved changes on one of its songs.
private struct AskBeforeLosingGroupKey: EnvironmentKey { static let defaultValue: @MainActor (@escaping () -> Void) -> Void = { $0() } }

extension EnvironmentValues {
    var askBeforeLosingGroup: @MainActor (@escaping () -> Void) -> Void {
        get { self[AskBeforeLosingGroupKey.self] }
        set { self[AskBeforeLosingGroupKey.self] = newValue }
    }
}
