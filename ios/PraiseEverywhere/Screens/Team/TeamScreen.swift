import SwiftUI

enum TeamSegment: String, CaseIterable, Hashable {
    case feed = "Feed", schedule = "Schedule", members = "Members"
}

/// The Team tab (PRD 7.3 screens 20 to 22, design TeamScreen): the feed of announcements, prayer requests and
/// devotions, the schedule, and the members. The nav bar names the church under the team.
struct TeamScreen: View {
    @Environment(ChurchStore.self) private var store
    @Environment(SyncEngine.self) private var sync
    @State var segment: TeamSegment = .feed
    @State private var composing = false
    @State private var menuPost: Post?
    @State private var confirming: PostConfirm?

    var body: some View {
        page
            .peScreenBackground()
            .navigationTitle(store.teamName)
            .navigationSubtitle(store.churchName)
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbar }
            .peSheet(isPresented: $composing, detent: .large, takesTyping: true, followsKeyboard: true) { NewPostSheet { composing = false } }
            .confirmationDialog("Post by \(menuPost?.author ?? "")", isPresented: menuShown, titleVisibility: .visible, presenting: menuPost) { post in
                PostMenu(post: post, confirming: $confirming)
            }
            .alert(item: $confirming) { $0.alert(store: store) }
    }

    private var page: some View {
        ScrollView {
            VStack(spacing: PESpace.s5) {
                PESegmentedControl(options: TeamSegment.allCases.map { PEOption(value: $0, label: $0.rawValue) }, selection: $segment)
                    .padding(.bottom, PESpace.s3)
                switch segment {
                case .feed: FeedList { menuPost = $0 }
                case .schedule: ScheduleList()
                case .members: MembersSegment()
                }
            }
            .padding(.horizontal, PELayout.screenMargin).padding(.bottom, PESpace.s9)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .refreshable { await sync.syncNow() }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if segment == .feed {
            ToolbarItem(placement: .topBarTrailing) {
                PEIconButton(icon: "square.and.pencil", variant: .tinted, size: 36, label: "New post") { composing = true }
            }
            .sharedBackgroundVisibility(.hidden) // the design's plain tinted circle, not a circle inside the bar's glass
        }
    }

    private var menuShown: Binding<Bool> {
        Binding(get: { menuPost != nil }, set: { if !$0 { menuPost = nil } })
    }
}

/// The feed: pinned announcement first, then newest first; refreshed each minute so the time labels and expiry keep up.
private struct FeedList: View {
    @Environment(ChurchStore.self) private var store
    let onMenu: (Post) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let posts = store.feed(at: context.date)
            VStack(spacing: PESpace.s5) {
                if posts.isEmpty {
                    PECard(variant: .tint) { Text("Nothing in the feed yet. Share a prayer request or a devotion with the team.").peText(.body) }
                }
                ForEach(posts) { post in
                    PostRow(post: post, now: context.date, onMenu: onMenu)
                }
            }
        }
    }
}

private struct PostRow: View {
    @Environment(ChurchStore.self) private var store
    let post: Post
    let now: Date
    let onMenu: (Post) -> Void

    var body: some View {
        let prayed = Binding(get: { store.isPrayed(post.id) }, set: { store.setPrayed($0, for: post.id) })
        PEPostCard(kind: post.kind.cardKind, author: post.author, role: store.role(of: post.author), time: post.timeLabel(now: now),
                   body_: post.body, verse: post.verse, praying: store.prayingCount(post), prayed: prayed,
                   expires: post.kind == .prayer ? post.expiryLabel : nil, pinned: post.pinned, onMenu: { onMenu(post) })
            .accessibilityIdentifier("post-\(post.id)")
    }
}

/// What the ⋯ on a post offers: your own post can be deleted; a teammate's can be reported or their posts blocked,
/// and the leader can remove it for everyone.
private struct PostMenu: View {
    @Environment(ChurchStore.self) private var store
    let post: Post
    @Binding var confirming: PostConfirm?

    var body: some View {
        if post.author == store.me.name {
            Button("Delete my post", role: .destructive) { confirming = .remove(post) }
        } else {
            Button("Report post") { confirming = .report(post) }
            Button("Block \(post.author)", role: .destructive) { confirming = .block(post) }
            if store.isLeader { Button("Remove post", role: .destructive) { confirming = .remove(post) } }
        }
    }
}

enum PostConfirm: Identifiable {
    case report(Post), remove(Post), block(Post)

    var id: String {
        switch self { case .report(let p): "report-\(p.id)"; case .remove(let p): "remove-\(p.id)"; case .block(let p): "block-\(p.id)" }
    }

    @MainActor func alert(store: ChurchStore) -> Alert {
        switch self {
        case .report(let post):
            let keeps = store.isLeader ? "stays in your reported list" : "the leader sees it"
            return Alert(title: Text("Report this post?"), message: Text("It leaves the feed and \(keeps)."),
                         primaryButton: .destructive(Text("Report")) { store.report(post.id) }, secondaryButton: .cancel())
        case .remove(let post):
            let mine = post.author == store.me.name
            return Alert(title: Text(mine ? "Delete this post?" : "Remove this post?"), message: Text("It leaves the feed for everyone."),
                         primaryButton: .destructive(Text(mine ? "Delete" : "Remove")) { store.remove(post.id) }, secondaryButton: .cancel())
        case .block(let post):
            return Alert(title: Text("Block \(post.author)?"), message: Text("Their posts leave your feed. You can unblock them from Members."),
                         primaryButton: .destructive(Text("Block")) { store.setBlocked(true, post.author) }, secondaryButton: .cancel())
        }
    }
}

extension PostKind {
    var cardKind: PEPostKind { switch self { case .announcement: .announcement; case .devotion: .devotion; case .prayer: .prayer } }
}
