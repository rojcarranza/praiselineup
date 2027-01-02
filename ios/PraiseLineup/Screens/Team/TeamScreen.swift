import Domain
import SwiftUI

enum TeamSegment: String, CaseIterable, Hashable {
    case feed = "Feed"
    case schedule = "Schedule"
    case members = "Members"
}

/// A group's page, which the Groups tab opens (PRD 7.3 screens 20 to 22, design TeamScreen): the feed of announcements and posts, the schedule,
/// and the members. The nav bar names the church under the team.
struct TeamScreen: View {
    @Environment(Store.self) private var store
    @Environment(SyncEngine.self) private var sync
    @Environment(PushModel.self) private var push
    @Environment(\.openFirstRun) private var openFirstRun
    @State var segment: TeamSegment = .feed
    @State private var composing = false
    @State private var startingGroup = false
    @State private var requesting = false
    @State private var confirming: PostConfirm?
    /// Set by a tapped report push: Members scrolls to the review list once it is on screen and the list is there.
    @State private var reviewList = ReviewListRequest.idle

    var body: some View {
        page
            .plScreenBackground()
            .navigationTitle(store.words.isBand ? store.churchName : store.teamName)
            .navigationSubtitle(store.words.isBand ? String(localized: "Band · \(store.people.count) people") : store.churchName)
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbar }
            .plForm(isPresented: $composing, draft: store.draftKey(.post), detent: .large, takesTyping: true, followsKeyboard: true) {
                NewPostSheet(onDone: $0)
            }
            .plForm(isPresented: $requesting, draft: store.draftKey(.songRequest), detent: .large, takesTyping: true, followsKeyboard: true) {
                RequestSongSheet(onDone: $0)
            }
            .startGroupSheet(isPresented: $startingGroup, onGroups: openFirstRun)
            .alert(item: $confirming) { $0.alert(store: store) }
            // A Getting started step asked for Members.
            .onChange(of: store.pendingMembers, initial: true) { _, asked in
                guard asked else { return }
                store.pendingMembers = false
                segment = .members
            }
            // A tapped "A post was reported" push opens Members at the leader's review list (PRD 7.3 screen 21).
            .onChange(of: push.page, initial: true) { _, page in
                guard page == .reports else { return }
                push.page = nil
                segment = .members
                reviewList = reviewList.after(.asked)
            }
    }

    private var page: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: PLSpace.s5) {
                    PLGroupTitleLine().frame(maxWidth: .infinity, alignment: .leading)
                    PLSegmentedControl(options: TeamSegment.allCases.map { PLOption(value: $0, label: $0.rawValue) }, selection: $segment)
                        .padding(.bottom, PLSpace.s3)
                    switch segment {
                    case .feed: FeedList(onRequest: { requesting = true }, confirming: $confirming)
                    case .schedule: ScheduleList()
                    case .members: MembersSegment()
                    }
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .plRefreshable { await sync.syncNow() }
            // After the update that put Members on screen, so the review list is there to scroll to. The list exists only while reports are
            // held, and they can arrive after the push did: the request waits for them, and for Members, instead of being spent on a first try.
            .onChange(of: reviewList, initial: true) { _, _ in scrollToReviewList(proxy) }
            .onChange(of: store.reportedPosts.count) { _, _ in scrollToReviewList(proxy) }
            .onChange(of: segment) { _, segment in
                reviewList = reviewList.after(.segmentChanged(segment))
                scrollToReviewList(proxy)
            }
        }
    }

    private func scrollToReviewList(_ proxy: ScrollViewProxy) {
        let next = reviewList.after(.shown(segment: segment, listShown: store.isLeader && !store.reportedPosts.isEmpty))
        guard next != reviewList else { return }
        reviewList = next
        DispatchQueue.main.async { withAnimation { proxy.scrollTo(MembersSegment.reviewList, anchor: .top) } }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        // In two or more groups, the Groups list this page opens from holds Start a group and Join with a code.
        if !store.isJustMe, !store.hasSeveralGroups {
            ToolbarItem(placement: .topBarTrailing) {
                StartOrJoinMenu(onStart: { startingGroup = true }, onJoin: { openFirstRun(.join) })
            }
            .sharedBackgroundVisibility(.hidden)
        }
        if segment == .feed {
            ToolbarItem(placement: .topBarTrailing) {
                PLIconButton(icon: "square.and.pencil", variant: .tinted, size: 36, label: store.words.isBand ? "New note" : "New post") { composing = true }
            }
            .sharedBackgroundVisibility(.hidden)  // the design's plain tinted circle, not a circle inside the bar's glass
        }
    }
}

/// A tapped "A post was reported" push asks Members to scroll to the review list. The ask waits until Members shows and the list is there,
/// and ends when the person moves to another segment. `after(_:)` makes every move; a move from `.waiting` on `.shown` is the scroll.
enum ReviewListRequest: Equatable {
    case idle, waiting

    enum Event: Equatable {
        case asked
        case segmentChanged(TeamSegment)
        case shown(segment: TeamSegment, listShown: Bool)
    }

    func after(_ event: Event) -> ReviewListRequest {
        switch event {
        case .asked: .waiting
        case .segmentChanged(let segment): segment == .members ? self : .idle
        case .shown(let segment, let listShown): segment == .members && listShown ? .idle : self
        }
    }
}

/// The feed: pinned announcement first, then newest first; refreshed each minute so the time labels keep up.
private struct FeedList: View {
    @Environment(Store.self) private var store
    let onRequest: () -> Void
    @Binding var confirming: PostConfirm?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let posts = store.feed()
            VStack(spacing: PLSpace.s5) {
                // A member asks the leaders for a song (PRD 6.3); a leader adds songs, so sees the requests as cards below.
                if !store.isLeader && !store.isJustMe {
                    PLButton(title: String(localized: "Request a song"), variant: .secondary, icon: "music-2", full: true, action: onRequest)
                        .accessibilityIdentifier("request-song")
                }
                if posts.isEmpty {
                    PLCard(variant: .tint) { Text(store.words.emptyFeed).plText(.body) }
                }
                ForEach(posts) { post in
                    PostRow(post: post, now: PLClock.now, confirming: $confirming)
                }
                if let verse = store.words.feedVerse, !store.isJustMe {
                    Text(verse).font(PLFont.display(16, italic: true, relativeTo: .callout)).foregroundStyle(PLColor.textSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, PLSpace.s3)
                        .accessibilityIdentifier("team-feed-verse")
                }
            }
        }
    }
}

private struct PostRow: View {
    @Environment(Store.self) private var store
    let post: Post
    let now: Date
    @Binding var confirming: PostConfirm?
    @State private var choosing = false

    var body: some View {
        VStack(spacing: PLSpace.s3) {
            PLPostCard(
                kind: post.kind.cardKind, kindLabel: store.words.title(of: post.kind), author: store.authorName(of: post), authorID: post.by.account,
                role: store.role(of: post.by), time: post.timeLabel(now: now),
                body_: post.body, verse: post.verse, pinned: post.pinned
            ) {
                PLPostMoreButton { choosing = true }
                    .confirmationDialog("Post by \(store.authorName(of: post))", isPresented: $choosing, titleVisibility: .visible) {
                        PostMenu(post: post, confirming: $confirming)
                    }
            }
            .accessibilityIdentifier("post-\(post.id)")
            if post.deliveryState.refusal != nil { refused }
        }
    }

    /// A post the server turned down stays here, marked, so its author can send it again or delete it (change 32, answer post_refused).
    private var refused: some View {
        VStack(alignment: .leading, spacing: PLSpace.s3) {
            Text(store.words.isBand ? "Not sent. The band has not seen this post." : "Not sent. The team has not seen this post.").plText(
                .footnote, color: PLColor.danger
            )
            .accessibilityIdentifier("post-refused-\(post.id)")
            HStack(spacing: PLSpace.s4) {
                PLButton(title: String(localized: "Try again"), variant: .secondary, size: .sm, action: { store.retry(post.id) })
                    .accessibilityIdentifier("post-retry-\(post.id)")
                PLButton(title: String(localized: "Delete"), variant: .destructive, size: .sm, action: { store.remove(post.id) })
                    .accessibilityIdentifier("post-delete-\(post.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PLSpace.s6)
    }
}

/// What the ⋯ on a post offers: your own post can be deleted; a teammate's can be reported or their posts blocked,
/// and the leader can remove it for everyone.
private struct PostMenu: View {
    @Environment(Store.self) private var store
    let post: Post
    @Binding var confirming: PostConfirm?

    var body: some View {
        if store.isMine(post) {
            Button("Delete my post", role: .destructive) { confirming = .remove(post) }
        } else {
            Button("Report post") { confirming = .report(post) }
            Button("Block \(store.authorName(of: post))", role: .destructive) { confirming = .block(post) }
            if store.isLeader { Button("Remove post", role: .destructive) { confirming = .remove(post) } }
        }
    }
}

enum PostConfirm: Identifiable {
    case report(Post)
    case remove(Post)
    case block(Post)

    var id: String {
        switch self {
        case .report(let p): "report-\(p.id)"
        case .remove(let p): "remove-\(p.id)"
        case .block(let p): "block-\(p.id)"
        }
    }

    @MainActor func alert(store: Store) -> Alert {
        switch self {
        case .report(let post):
            let message =
                store.isLeader
                ? String(localized: "It leaves the feed and stays in your reported list.") : String(localized: "It leaves the feed and the leader sees it.")
            return Alert(
                title: Text("Report this post?"), message: Text(message),
                primaryButton: .destructive(Text("Report")) { store.report(post.id) }, secondaryButton: .cancel())
        case .remove(let post):
            let mine = store.isMine(post)
            return Alert(
                title: Text(mine ? String(localized: "Delete this post?") : String(localized: "Remove this post?")),
                message: Text("It leaves the feed for everyone."),
                primaryButton: .destructive(Text(mine ? String(localized: "Delete") : String(localized: "Remove"))) { store.remove(post.id) },
                secondaryButton: .cancel())
        case .block(let post):
            return Alert(
                title: Text("Block \(store.authorName(of: post))?"), message: Text("Their posts leave your feed. You can unblock them from Members."),
                primaryButton: .destructive(Text("Block")) { store.setBlocked(true, post.by) }, secondaryButton: .cancel())
        }
    }
}

extension PostKind {
    var cardKind: PLPostKind {
        switch self {
        case .announcement: .announcement
        case .post: .post
        case .songRequest: .songRequest
        }
    }
}
