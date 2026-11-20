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
        guard let account = state.account, account.church != nil else { return LaunchState.current.int("team").map(SampleChurch.band(of:)) ?? SampleChurch.people }
        return account.members.map { Member(name: $0.displayName, role: $0.role.detail(in: kind, part: $0.part)) }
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
            let sameGroup = state.account.map { $0.church?.id == account.church?.id } ?? false
            let was = sameGroup ? state.account?.members : account.church.flatMap { state.parked?[$0.id.uuidString]?.members }
            if let old = state.account?.church, old.id != account.church?.id { state.parkOpenGroup() }
            if let new = account.church, state.account?.church?.id != new.id { state.unpark(new.id) }
            // The member list brings a person under a new name since this phone last held the group's list, open or parked: their saved
            // parts, posts and blocks follow (PLS-569).
            if let was { state.rekey(ChurchState.renames(from: was, to: account.members)) }
            state.account = account
        }
        if let church = account.church { syncChurch(church.id, isLeader: church.role.isLeader) }
    }

    /// Signing out: this device forgets who signed in, and first run shows again. Songs and settings stay.
    func clearAccount() { mutate { $0.account = nil; $0.memberName = nil } }

    /// Signing out for good, or deleting an account but keeping the songs: every group's rows, dates, feed and unsent changes leave this
    /// device; this person's own songs, setlist and settings stay. A person who was in a group sees Welcome next; a Just me player stays on Practice.
    func dropGroups() {
        mutate { state in
            let hadGroup = state.account?.church != nil || state.parked?.isEmpty == false
            state.forgetOpenGroup()
            let ownIDs = Set(state.customSongs.filter { $0.own == true }.map(\.id))
            state.customSongs.removeAll { $0.own != true }
            state.ink = state.ink?.filter { ownIDs.contains($0.key) }
            state.sharedInk = nil
            state.parked = nil
            state.groupGuide = nil
            state.sync = nil
            state.myAway = nil
            state.account = nil
            state.memberName = nil
            state.services = nil; state.lineups = nil; state.readyEvent(.cleared); state.teamBpm = [:]; state.dismissedAnnouncement = nil
            state.team = TeamState(posts: SampleTeam.posts(now: .now))
            if hadGroup { state.justMe = nil }
        }
    }

    /// Delete my account: nothing of the church or the person stays on this device.
    func wipe() {
        mutate { $0 = ChurchState(); $0.team = TeamState(posts: SampleTeam.posts(now: .now)) }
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
            .filter { !t.removed.contains($0.id) && !t.reported.contains($0.id) && !t.blocked.contains($0.author) }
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

    /// Posts as this person. Announcements are the leader's and are pinned.
    @discardableResult
    func post(_ kind: PostKind, body: String, at now: Date = .now, id: String = "post-\(UUID().uuidString.prefix(8))") -> Post {
        let post = Post(id: id, kind: kind, author: me.name, body: body.trimmingCharacters(in: .whitespacesAndNewlines),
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
        updateTeam { $0.reported.insert(id) }; enqueue(.report(id))
    }

    /// The leader read the report and keeps the post: it leaves the list, and every open report on it is resolved on the server.
    func dismissReport(_ id: String) {
        let id = state.currentPostID(id)
        let resolved = takeReports(on: id)
        updateTeam { $0.reported.remove(id) }
        resolved.forEach { enqueue(.resolveReport($0)) }
    }

    /// The leader removes a post, or an author removes their own. The post is deleted on the server, and a leader's open reports on it are
    /// resolved there, since the leader has decided.
    func remove(_ id: String) {
        let id = state.currentPostID(id)
        // A post that never went (still waiting, or refused) is withdrawn: it and its queued send go, so teammates never hear of it.
        if let post = post(id), !ChurchState.isServerID(id), post.deliveryState != .sending, post.deliveryState.refusal != nil || cancel(.post(id)) {
            mutate { $0.movePost(id, .deleted); $0.team?.reported.remove(id) }
            return
        }
        let resolved = takeReports(on: id)
        updateTeam { $0.removed.insert(id); $0.reported.remove(id) }
        enqueue(.removePost(id))
        resolved.forEach { enqueue(.resolveReport($0)) }
    }

    private func takeReports(on postID: String) -> [String] {
        var taken: [String] = []
        if state.sync?.reports != nil { mutate { taken = $0.takeReports(on: postID) } }
        return taken
    }

    func isBlocked(_ name: String) -> Bool { team.blocked.contains(name) }

    func setBlocked(_ blocked: Bool, _ name: String) {
        updateTeam { if blocked { $0.blocked.insert(name) } else { $0.blocked.remove(name) } }
        enqueue(.block(name))
    }
}
