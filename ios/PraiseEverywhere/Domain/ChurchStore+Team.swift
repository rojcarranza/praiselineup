import Foundation

/// The team feed and this person's identity (PRD 6.1 G, 7.3 screens 18 to 21), kept in the church store on this device.
/// Until the backend exists, teammates and their posts are sample data; what this person does is saved here.
extension ChurchStore {
    // MARK: Who I am

    /// This person once first run (or a routed launch) has said who they are; nil shows Welcome. `me` stands in with the
    /// sample leader until then.
    var identity: Member? {
        if let account = state.account { return account.church == nil ? nil : me }
        return state.memberName == nil ? nil : me
    }

    func setIdentity(_ identity: Identity) { setMe(identity.name) }

    var people: [Member] {
        guard let account = state.account, account.church != nil else { return LaunchState.current.int("team").map(SampleChurch.band(of:)) ?? SampleChurch.people }
        return account.members.map { Member(name: $0.displayName, role: $0.role.detail) }
    }

    // MARK: The account (piece 5)

    var account: AccountSnapshot? { state.account }

    /// The church's name: the signed-in church, or the sample church before sign-in.
    var churchName: String { state.account?.church?.name ?? SampleChurch.churchName }
    var teamName: String { state.account?.church == nil ? SampleChurch.teamName : state.account?.teamName ?? SampleChurch.teamName }

    func setAccount(_ account: AccountSnapshot) {
        mutate { $0.account = account }
        if let church = account.church { syncChurch(church.id, isLeader: church.role.isLeader) }
    }

    /// Signing out: this device forgets who signed in, and first run shows again. Songs and settings stay.
    func clearAccount() { mutate { $0.account = nil; $0.memberName = nil } }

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

    /// What this person sees: no removed or reported posts, nothing from a blocked teammate, no expired prayer
    /// requests; pinned announcements first, then newest first.
    func feed(at now: Date = .now) -> [Post] {
        let t = team
        return t.posts
            .filter { !t.removed.contains($0.id) && !t.reported.contains($0.id) && !t.blocked.contains($0.author) && !$0.isExpired(at: now) }
            .sorted { a, b in
                if a.pinned != b.pinned { return a.pinned }
                return a.createdAt > b.createdAt
            }
    }

    /// Posts this person reported, for the leader's review (PRD 6.1 G: "appears in the leader's review list").
    var reportedPosts: [Post] {
        let t = team
        return t.posts.filter { t.reported.contains($0.id) && !t.removed.contains($0.id) }.sorted { $0.createdAt > $1.createdAt }
    }

    func post(_ id: String) -> Post? { team.posts.first { $0.id == id } }

    /// Posts as this person. Announcements are the leader's and are pinned.
    @discardableResult
    func post(_ kind: PostKind, body: String, keep: Bool = false, at now: Date = .now, id: String = "post-\(UUID().uuidString.prefix(8))") -> Post {
        let post = Post(id: id, kind: kind, author: me.name, body: body.trimmingCharacters(in: .whitespacesAndNewlines),
                        createdAt: now, keep: kind == .prayer && keep, pinned: kind == .announcement)
        updateTeam { $0.posts.append(post) }
        enqueue(.post(post.id))
        return post
    }

    // MARK: Praying

    func isPrayed(_ id: String) -> Bool { team.prayed.contains(id) }

    /// Teammates praying plus this person's own tap.
    func prayingCount(_ post: Post) -> Int { post.praying + (isPrayed(post.id) ? 1 : 0) }

    func setPrayed(_ on: Bool, for id: String) {
        updateTeam { if on { $0.prayed.insert(id) } else { $0.prayed.remove(id) } }
        enqueue(.praying(id))
    }

    // MARK: Keeping, reporting, blocking and removing

    /// The author keeps a prayer request past 30 days, or lets it expire again.
    func setKeep(_ keep: Bool, for id: String) {
        updateTeam { t in
            if let i = t.posts.firstIndex(where: { $0.id == id }) { t.posts[i].keep = keep }
        }
        enqueue(.keep(id))
    }

    /// Hidden from this person at once and listed for the leader.
    func report(_ id: String) { updateTeam { $0.reported.insert(id) }; enqueue(.report(id)) }

    /// The leader read the report and keeps the post.
    func dismissReport(_ id: String) { updateTeam { $0.reported.remove(id) } }

    /// The leader removes a post, or an author removes their own.
    func remove(_ id: String) { updateTeam { $0.removed.insert(id); $0.reported.remove(id) }; enqueue(.removePost(id)) }

    func isBlocked(_ name: String) -> Bool { team.blocked.contains(name) }

    func setBlocked(_ blocked: Bool, _ name: String) {
        updateTeam { if blocked { $0.blocked.insert(name) } else { $0.blocked.remove(name) } }
        enqueue(.block(name))
    }
}
