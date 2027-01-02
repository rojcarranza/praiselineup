import Domain
import Foundation

/// The team feed and this person's identity (PRD 6.1 G, 7.3 screens 18 to 21), kept in the church store on this device.
/// Until the backend exists, teammates and their posts are sample data; what this person does is saved here.
extension Store {
    // MARK: Who I am

    /// This person once first run (or a routed launch) has said who they are; nil shows Welcome. `me` stands in with the
    /// sample leader until then.
    var identity: Member? {
        if contentState.justMe, contentState.account?.church == nil { return me }
        if let account = contentState.account { return account.church == nil ? nil : me }
        return contentState.memberName == nil ? nil : me
    }

    func setIdentity(_ identity: Identity) { setMe(identity.name) }

    var people: [Member] {
        guard let account = contentState.account, account.church != nil else {
            return launchOptions.teamSize.map(SampleGroup.band(of:)) ?? SampleGroup.people
        }
        return account.members.map { Member(name: $0.displayName, role: $0.role.detail(in: kind, part: $0.part), key: .account($0.userID)) }
    }

    // MARK: The account (piece 5)

    var account: AccountSnapshot? { groupStore.account }

    /// The church's name: the signed-in church, or the sample church before sign-in.
    var churchName: String { groupStore.churchName }
    var teamName: String { groupStore.teamName }

    func setAccount(_ account: AccountSnapshot) {
        var account = account
        account.members = account.members.naming(account.user)
        if let church = account.church { account.church = state.keepingOwn(church) }
        // Only a sign-in says which kind it was; every later refresh of the same person keeps it.
        if account.signedInWith == nil, state.account?.user.id == account.user.id { account.signedInWith = state.account?.signedInWith }
        mutate { state in
            // Another group (or none) opens: the open group is set aside, and the new one is the group already held under its id, if any.
            if let old = state.account?.church, old.id != account.church?.id { state.setAsideOpenGroup(keepingSend: true) }
            state.account = account
            state.move(.account(user: account.user.id, open: account.church?.id))
        }
        if let church = account.church { syncChurch(church.id, isLeader: church.role.isLeader) }
    }

    /// A sign-in was answered: this phone holds the person, and their groups are still to be read. Groups parked for another person (a
    /// session the server ended, then someone else signing in) leave now with their guide, so their unsent songs never go to this person's
    /// group, and what the ended person made of songs that are not their own leaves too (`forgetMarks`), as do the starter songs' settings
    /// and switch of a different person who signed out here; groups parked for this same person stay, with their marks, and come back as they open.
    func startSession(_ account: AccountSnapshot) {
        var account = account
        if account.signedInWith == nil, state.account?.user.id == account.user.id { account.signedInWith = state.account?.signedInWith }
        removeKeptCopies(notOf: account.user.id)
        mutate { state in
            let ownIDs = state.ownSongIDs
            state.handStarterSongs(to: account.user.id)
            switch state.session {
            case .ended(let before) where before != account.user.id:
                state.forgetMarks(exceptOn: ownIDs.contains)
                state.starterPrefsUnsent = nil
                state.markOwnSongsUnheard()
            case .signedOut:
                // Signing out in 0.7 and earlier left the settings and saved versions of a group's songs on the phone.
                state.forgetMarks { !SavedState.isServerID($0) || ownIDs.contains($0) }
                if let before = state.starterPrefsUnsent?.userID, before != account.user.id {
                    state.prefs = state.prefs.filter { !state.isBundledStarter($0.key) }
                    state.starterPrefsUnsent = nil
                }
                state.handStarterPrefs(to: account.user.id)
            default: break
            }
            let leaving = state.parked.filter { $0.value.owner != nil && $0.value.owner != account.user.id }.keys.map { $0 }
            for id in leaving { state.forgetGroup(id) }
            state.account = account
            state.move(.signedIn(user: account.user.id))
        }
    }

    /// The server ended the session (it ran out, or the account is gone): this device forgets who signed in, and first run shows again, or
    /// Just me for a person who began there. Songs and settings stay. The open group is set aside under the person and every other group
    /// hides, so a queued change and an unsent song are still here when the same person signs in again; they are never dropped.
    func endSession() {
        mutate { state in
            guard let me = state.account?.user.id else { return }
            state.setAsideOpenGroup()
            for id in Array(state.groups.keys) where state.groups[id]?.owner == nil { state.groups[id]?.owner = me }
            state.move(.ended)
            state.account = nil
            state.memberName = nil
        }
    }

    /// Signing out for good, or deleting an account but keeping the songs: every group's rows, dates, feed and unsent changes leave this
    /// device, with what the person made of those songs; this person's own songs, setlist and settings stay, their settings for the starter
    /// songs among them, until somebody else signs in. A person who began as Just me lands on Just me, with their songs in view (as leaving
    /// their last group does); one who began with a group sees Welcome next.
    func dropGroups() {
        mutate { $0.signOutForGood() }
    }

    /// Delete my account, or Start over: nothing of the church or the person stays on this device, as on a new install. The store's files go
    /// first (`eraseFiles`), Listen's device-only records go with the rows (`DeviceKeys.forgetAll`), and `onWiped` runs `DeviceErase`,
    /// which forgets every choice kept outside the store.
    func wipe() {
        eraseFiles {
            mutate {
                $0 = SavedState()
                $0.membersByAccount = true
                $0.team = TeamState(posts: SampleTeam.posts(now: PLClock.now))
            }
            deletedMarkup = [:]
            DeviceKeys.forgetAll(in: listenDefaults)
            onWiped?()
            // Also for a player on their own, whom no change of session tells of.
            onPersonLeft?()
        }
    }

    // MARK: The feed

    var team: TeamState { contentState.team ?? TeamState() }

    private func updateTeam(_ change: (inout TeamState) -> Void) {
        var t = team
        change(&t)
        mutate { $0.team = t }
    }

    /// What this person sees: no removed or reported posts and nothing from a blocked teammate; pinned announcements first,
    /// then newest first.
    func feed() -> [Post] {
        let t = team
        return t.posts
            .filter { !t.removed.contains($0.id) && !t.reported.contains($0.id) && !t.blocked.contains($0.by) }
            .sorted { a, b in
                if a.pinned != b.pinned { return a.pinned }
                return a.createdAt > b.createdAt
            }
    }

    /// The leader's review list (PRD 6.1 G: a reported post "appears in the leader's review list"), one row a post: the posts reported on
    /// this phone that the server does not list yet, then every open report the server holds for the group, newest first. A post removed
    /// since has nothing left to decide. Before there is a group on the server, only the posts reported here. A row's time is the report's.
    var reportedPosts: [Post] {
        let t = team
        let open = (contentState.sync?.reports ?? []).reversed().filter { !$0.postRemoved && !t.removed.contains($0.postID.uuidString) }
        var listed: Set<String> = []
        let server = open.compactMap { report -> Post? in
            let id = report.postID.uuidString
            guard listed.insert(id).inserted else { return nil }
            let wire = SongRequestWire.incoming(kind: report.postKind, body: report.postBody)
            return Post(id: id, kind: wire.kind, author: report.authorName, body: wire.body, createdAt: report.createdAt ?? .now)
        }
        let mine = t.posts.filter { t.reported.contains($0.id) && !t.removed.contains($0.id) && !listed.contains($0.id) }.sorted { $0.createdAt > $1.createdAt }
        return mine + server
    }

    func post(_ id: String) -> Post? { team.posts.first { $0.id == id } }

    /// Whether this person wrote the post: by account in a group on the server, so a teammate with the same name is someone else (PLS-587).
    func isMine(_ post: Post) -> Bool { post.by == me.key }

    /// The author's name as the member list has it now, so a rename shows at once; the name the post came with for anyone the list does not hold.
    func authorName(of post: Post) -> String { post.authorKey.flatMap { contentState.name(of: $0) } ?? post.author }

    /// Posts as this person. Announcements are the leader's and are pinned.
    @discardableResult
    func post(_ kind: PostKind, body: String, at now: Date = PLClock.now, id: String = "post-\(UUID().uuidString.prefix(8))") -> Post {
        let post = Post(
            id: id, kind: kind, author: me.name, authorKey: me.key, body: body.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now, pinned: kind == .announcement)
        updateTeam { $0.posts.append(post) }
        enqueue(.post(post.id))
        return post
    }

    // MARK: Reporting, blocking and removing

    /// Try again on a refused post: it waits to be sent again.
    func retry(_ id: String) {
        let id = state.currentPostID(id)
        guard post(id)?.deliveryState.refusal != nil else { return }
        mutate { $0.movePost(id, .retried) }
        enqueue(.post(id))
    }

    /// Whether the open group holds this post, by the id it goes by now: on its feed, or in a report the server lists for its leader. A post's
    /// menu can outlive its group, and a request about another group's post must not wait to be sent to this one.
    private func holdsPost(_ id: String) -> Bool {
        post(id) != nil || state.sync?.reports.contains { $0.postID.uuidString == id } == true
    }

    /// Hidden from this person at once and listed for the leader.
    func report(_ id: String) {
        let id = state.currentPostID(id)
        guard holdsPost(id) else { return }
        updateTeam { $0.reported.insert(id) }
        enqueue(.report(id))
    }

    /// The leader read the report and keeps the post: it leaves the list, and every open report on it is resolved on the server.
    func dismissReport(_ id: String) {
        let id = state.currentPostID(id)
        guard holdsPost(id) else { return }
        let resolved = takeReports(on: id)
        updateTeam { $0.reported.remove(id) }
        for reportID in resolved { enqueue(.resolveReport(reportID)) }
    }

    /// The leader removes a post, or an author removes their own. The post is deleted on the server, and a leader's open reports on it are
    /// resolved there, since the leader has decided.
    func remove(_ id: String) {
        let id = state.currentPostID(id)
        // A post that never went (still waiting, or refused) is withdrawn: it and its queued send go, so teammates never hear of it.
        if let post = post(id), !SavedState.isServerID(id), post.deliveryState != .sending, post.deliveryState.refusal != nil || cancel(.post(id)) {
            mutate {
                $0.movePost(id, .deleted)
                $0.team?.reported.remove(id)
            }
            return
        }
        guard holdsPost(id) else { return }
        let resolved = takeReports(on: id)
        updateTeam {
            $0.removed.insert(id)
            $0.reported.remove(id)
        }
        enqueue(.removePost(id))
        for reportID in resolved { enqueue(.resolveReport(reportID)) }
    }

    /// The leader has decided on the post, so their own report of it that still waits never goes: it would put a kept post back on the list and
    /// tell the other leaders of a removed one.
    private func takeReports(on postID: String) -> [String] {
        cancel(.report(postID))
        var taken: [String] = []
        if state.sync?.reports.isEmpty == false { mutate { taken = $0.takeReports(on: postID) } }
        return taken
    }

    /// The person joined a group that is still on this phone, as after a leader took them out of it. While they were out, the server answered
    /// that it has no such thing to each removal and report that went, and the queue took that as done. So what is hidden here with nothing
    /// left to send shows again, and the next pull reads the whole group.
    func rejoined(_ id: UUID) {
        _ = inGroup(id) { store in
            let held = store.state
            store.mutate {
                $0.team?.removed.formIntersection((held.team?.removed ?? []).filter { held.hasPending(.removePost($0)) })
                $0.team?.reported.formIntersection((held.team?.reported ?? []).filter { held.hasPending(.report($0)) })
                $0.sync?.since = nil
            }
        }
    }

    func isBlocked(_ person: PersonKey) -> Bool { team.blocked.contains(person) }

    func setBlocked(_ blocked: Bool, _ person: PersonKey) {
        updateTeam { if blocked { $0.blocked.insert(person) } else { $0.blocked.remove(person) } }
        enqueue(.block(person))
    }
}

extension SavedState {
    /// Whose settings a change here is: the signed-in person's, or those of the person whose sign-in the server ended, who keeps the Library
    /// when they began as Just me. Nil when nobody was signed in or they signed out by choice: the phone cannot say who comes next.
    var settingsOwner: UUID? {
        if case .ended(let user) = session { return user }
        return account?.user.id
    }

    /// Whose the Starter songs switch is once `user` signs in. Their own choice stays as it is, sent or not. Anybody else's leaves the phone. One a
    /// Just me player made with nobody signed in goes to this account. Runs before the session moves, which is what names the person before.
    fileprivate mutating func handStarterSongs(to user: UUID) {
        let owner = settingsOwner ?? starterSongsOwner
        starterSongsOwner = nil
        if owner == user { return }
        // Unsent under no name is what somebody left behind in a store saved before `starterSongsOwner`.
        if owner != nil || starterSongsUnsent == true {
            showStarterSongs = nil
            starterSongsUnsent = nil
        } else if justMe, showStarterSongs != nil {
            starterSongsUnsent = true
        }
    }

    /// `Store.dropGroups`, and what a launch does for a person whose mark is gone (`forgetUnmarked`).
    mutating func signOutForGood() {
        // Names whose starter settings stay, for `startSession`; a value that already names them holds what the server has not taken.
        if let me = account?.user.id, starterPrefsUnsent?.userID != me { starterPrefsUnsent = .init(userID: me) }
        if showStarterSongs != nil { starterSongsOwner = settingsOwner }
        forgetOpenGroup()
        let starterSettings = prefs.filter { isBundledStarter($0.key) }
        forgetMarks(exceptOn: ownSongIDs.contains)
        prefs.merge(starterSettings) { own, _ in own }
        parked = [:]
        groupGuide = [:]
        myAway = MyAway()
        unsent.handle(.awayDropped)
        // Whoever signs in next may be somebody else, and what stays then holds no earlier words either.
        markOwnSongsUnheard()
        account = nil
        memberName = nil
        clearRows(team: TeamState(posts: SampleTeam.posts(now: PLClock.now)))
        move(.signedOut)
    }

    fileprivate var ownSongIDs: Set<String> { Set(customSongs.filter { $0.own == true }.map(\.id)) }

    /// What people made of songs beside the songs themselves leaves the phone: drawings, line notes, saved versions and settings, but for the
    /// songs `stays` names.
    mutating func forgetMarks(exceptOn stays: (String) -> Bool) {
        ink = ink.filter { stays($0.key) }
        lineNotes = lineNotes.filter { stays($0.key) }
        revisions = revisions?.filter { stays($0.key) }
        prefs = prefs.filter { stays($0.key) }
    }
}
