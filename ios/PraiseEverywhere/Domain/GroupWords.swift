import Foundation

/// The words that follow a group's kind (PRD 7.7): a church team reads Sunday, Team and posts; a band reads Gigs, Band and notes.
/// A band never reads CCLI, SongSelect, devotion or prayer.
struct GroupWords: Equatable {
    var kind: GroupKind

    var isBand: Bool { kind == .band }

    /// The first tab, and the title of its page.
    var homeTab: String { isBand ? "Gigs" : "Sunday" }
    var homeTitle: String { isBand ? "Next gig" : "This Sunday" }
    /// The fourth tab.
    var groupTab: String { isBand ? "Band" : "Team" }
    /// "this Sunday" or "this gig", for a sentence about the date that the setlist is for.
    var thisDate: String { isBand ? "this gig" : "this Sunday" }
    /// "church" or "band", for a sentence about the whole group.
    var noun: String { isBand ? "band" : "church" }
    var nounTitle: String { isBand ? "Band" : "Church" }
    /// What the people in the group are called in a sentence: "your team" or "your band".
    var group: String { isBand ? "band" : "team" }
    /// The badge on a song played in a key other than the group's.
    var notGroupKey: String { isBand ? "Not the band's key" : "Not the team key" }
    /// A post is a note in a band; an announcement is an announcement in both.
    func title(of post: PostKind) -> String { post == .post && isBand ? "Note" : post.title }
    var postPrompt: String { isBand ? "Share a note with your band" : "Share with your team" }
    var emptyFeed: String {
        isBand ? "Nothing in the feed yet. Share a note with the band, or a leader can pin an announcement."
               : "Nothing in the feed yet. Share a devotion, a prayer request or anything else with the team."
    }
    /// The button and menu item that remove one date: "Remove this service", or "Remove this gig" in a band.
    func removeThis(_ kind: DateKind) -> String { isBand ? "Remove this \(kind.rawValue)" : "Remove this service" }
    func removeMenuItem(_ kind: DateKind) -> String { isBand ? "Remove \(kind.rawValue)" : "Remove service" }
    var editMenuItem: String { isBand ? "Edit parts" : "Edit who plays" }
    /// The Library chip that holds the group's songs.
    var libraryChip: String { isBand ? "Band" : "Church" }
}

extension ChurchStore {
    var kind: GroupKind { state.account?.church?.kind ?? .church }
    var words: GroupWords { GroupWords(kind: kind) }
}

extension AppSection {
    /// The first and fourth tab follow the group's kind, or Just me (PRD 7.2).
    func title(_ words: GroupWords, justMe: Bool = false) -> String {
        if justMe { return title(justMe: true) }
        return switch self { case .sunday: words.homeTab; case .team: words.groupTab; default: title }
    }
}

extension AppSection {
    /// The tab's name for this person right now: Practice and Groups for Just me, the group's words for one group, Lineup and Groups for two or more.
    @MainActor func title(_ store: ChurchStore) -> String {
        if store.hasSeveralGroups { return switch self { case .sunday: "Lineup"; case .team: "Groups"; default: title } }
        return title(store.words, justMe: store.isJustMe)
    }
}
