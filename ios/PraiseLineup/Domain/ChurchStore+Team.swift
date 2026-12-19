import Foundation

/// The team feed and this person's identity (PRD 6.1 G, 7.3 screens 18 to 21), kept in the church store on this device.
/// Until the backend exists, teammates and their posts are sample data; what this person does is saved here.
extension ChurchStore {
    // MARK: Who I am

    /// This person once first run (or a routed launch) has said who they are; nil shows Welcome. `me` stands in with the
    /// sample leader until then.
    var identity: Member? {
        if state.justMe == true, state.account?.church == nil { return me }
        if let account = state.account { return account.church == nil ? nil : me }
        return state.memberName == nil ? nil : me
    }

    func setIdentity(_ identity: Identity) { setMe(identity.name) }

    var people: [Member] {
        guard let account = state.account, account.church != nil else {
            return LaunchState.current.int("team").map(SampleChurch.band(of:)) ?? SampleChurch.people
        }
        return account.members.map { Member(name: $0.displayName, role: $0.role.detail(in: kind, part: $0.part), key: .account($0.userID)) }
    }

    // MARK: The account (piece 5)

    var account: AccountSnapshot? { state.account }

    /// The church's name: the signed-in church, or the sample church before sign-in.
    var churchName: String { state.account?.church?.name ?? SampleChurch.churchName }
    var teamName: String { state.account?.church == nil ? SampleChurch.teamName : state.account?.teamName ?? SampleChurch.teamName }

    func setAccount(_ account: AccountSnapshot) {
        var account = account
        account.members = account.members.naming(account.user)
        if let church = account.church { account.church = keepingLook(church) }
        // Only a sign-in says which kind it was; every later refresh of the same person keeps it.
        if account.signedInWith == nil, state.account?.user.id == account.user.id { account.signedInWith = state.account?.signedInWith }
        mutate { state in
            // Another group (or none) opens: the open group's rows park, and the new group's come back if it was parked before.
            if let old = state.account?.church, old.id != account.church?.id { state.parkOpenGroup(keepingSend: true) }
            if let new = account.church, state.account?.church?.id != new.id { state.unpark(new.id) }
            state.account = account
            state.move(.account(user: account.user.id, open: account.church?.id))
        }
        if let church = account.church { syncChurch(church.id, isLeader: church.role.isLeader) }
    }

    /// A sign-in was answered: this phone holds the person, and their groups are still to be read. Groups parked for another person (a
    /// session the server ended, then someone else signing in) leave now with their guide, so their unsent songs never go to this person's
    /// group, and the ended person's private ink and line notes on songs that are not their own leave too; groups parked for this same
    /// person stay, with their marks, and come back as they open.
    func startSession(_ account: AccountSnapshot) {
        var account = account
        if account.signedInWith == nil, state.account?.user.id == account.user.id { account.signedInWith = state.account?.signedInWith }
        mutate { state in
            if case .ended(let before) = state.session, before != account.user.id {
                let ownIDs = Set(state.customSongs.filter { $0.own == true }.map(\.id))
                state.ink = state.ink?.filter { ownIDs.contains($0.key) }
                state.lineNotes = state.lineNotes?.filter { ownIDs.contains($0.key) }
            }
            let leaving = state.parked?.filter { $0.value.owner != nil && $0.value.owner != account.user.id }.keys.map { $0 } ?? []
            for id in leaving {
                state.parked?[id] = nil
                state.groupGuide?[id] = nil
            }
            if state.parked?.isEmpty == true { state.parked = nil }
            state.account = account
            state.move(.signedIn(user: account.user.id))
        }
    }

    /// The server ended the session (it ran out, or the account is gone): this device forgets who signed in, and first run shows again, or
    /// Just me for a person who began there. Songs and settings stay. The open group's rows park under the person and every parked group
    /// hides, so a queued change and an unsent song are still here when the same person signs in again; they are never dropped.
    func endSession() {
        mutate { state in
            guard let me = state.account?.user.id else { return }
            state.parkOpenGroup()
            for id in state.parked?.keys.map({ $0 }) ?? [] where state.parked?[id]?.owner == nil { state.parked?[id]?.owner = me }
            state.move(.ended)
            state.account = nil
            state.memberName = nil
        }
    }

    /// Signing out for good, or deleting an account but keeping the songs: every group's rows, dates, feed and unsent changes leave this
    /// device; this person's own songs, setlist and settings stay. A person who began as Just me lands on Just me, with their songs in view
    /// (as leaving their last group does); one who began with a group sees Welcome next.
    func dropGroups() {
        mutate { state in
            state.forgetOpenGroup()
            let ownIDs = Set(state.customSongs.filter { $0.own == true }.map(\.id))
            state.ink = state.ink?.filter { ownIDs.contains($0.key) }
            state.lineNotes = state.lineNotes?.filter { ownIDs.contains($0.key) }
            state.parked = nil
            state.groupGuide = nil
            state.myAway = nil
            state.account = nil
            state.memberName = nil
            state.clearRows(team: TeamState(posts: SampleTeam.posts(now: PLClock.now)))
            state.move(.signedOut)
        }
    }

    /// Delete my account, or Start over: nothing of the church or the person stays on this device, as on a new install. Store files kept aside
    /// go first (`eraseFiles`), Listen's device-only records go with the rows (`DeviceKeys.forgetAll`), and `onWiped` runs `DeviceErase`,
    /// which forgets every choice kept outside the store.
    func wipe() {
        eraseFiles()
        mutate {
            $0 = ChurchState()
            $0.membersByAccount = true
            $0.team = TeamState(posts: SampleTeam.posts(now: PLClock.now))
        }
        DeviceKeys.forgetAll(in: listenDefaults)
        onWiped?()
    }

    // MARK: The feed

    var team: TeamState { state.team ?? TeamState() }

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
        let open = (state.sync?.reports ?? []).reversed().filter { !$0.postRemoved && !t.removed.contains($0.postID.uuidString) }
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
    func authorName(of post: Post) -> String { post.authorKey.flatMap { state.name(of: $0) } ?? post.author }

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

    /// Hidden from this person at once and listed for the leader.
    func report(_ id: String) {
        let id = state.currentPostID(id)
        updateTeam { $0.reported.insert(id) }
        enqueue(.report(id))
    }

    /// The leader read the report and keeps the post: it leaves the list, and every open report on it is resolved on the server.
    func dismissReport(_ id: String) {
        let id = state.currentPostID(id)
        let resolved = takeReports(on: id)
        updateTeam { $0.reported.remove(id) }
        for reportID in resolved { enqueue(.resolveReport(reportID)) }
    }

    /// The leader removes a post, or an author removes their own. The post is deleted on the server, and a leader's open reports on it are
    /// resolved there, since the leader has decided.
    func remove(_ id: String) {
        let id = state.currentPostID(id)
        // A post that never went (still waiting, or refused) is withdrawn: it and its queued send go, so teammates never hear of it.
        if let post = post(id), !ChurchState.isServerID(id), post.deliveryState != .sending, post.deliveryState.refusal != nil || cancel(.post(id)) {
            mutate {
                $0.movePost(id, .deleted)
                $0.team?.reported.remove(id)
            }
            return
        }
        let resolved = takeReports(on: id)
        updateTeam {
            $0.removed.insert(id)
            $0.reported.remove(id)
        }
        enqueue(.removePost(id))
        for reportID in resolved { enqueue(.resolveReport(reportID)) }
    }

    private func takeReports(on postID: String) -> [String] {
        var taken: [String] = []
        if state.sync?.reports != nil { mutate { taken = $0.takeReports(on: postID) } }
        return taken
    }

    func isBlocked(_ person: PersonKey) -> Bool { team.blocked.contains(person) }

    func setBlocked(_ blocked: Bool, _ person: PersonKey) {
        updateTeam { if blocked { $0.blocked.insert(person) } else { $0.blocked.remove(person) } }
        enqueue(.block(person))
    }
}
