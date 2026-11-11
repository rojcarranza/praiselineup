import Foundation

/// The words that follow a group's kind (PRD 7.7): a church team reads Sunday, Team and posts; a band reads Gigs, Band and notes.
/// A band never reads CCLI, SongSelect, devotion or prayer.
struct GroupWords: Equatable {
    var kind: GroupKind

    var isBand: Bool { kind == .band }

    /// The first tab, and the title of its page.
    var homeTab: String { isBand ? String(localized: "Gigs") : String(localized: "Sunday") }
    var homeTitle: String { isBand ? String(localized: "Next gig") : String(localized: "This Sunday") }
    /// The fourth tab.
    var groupTab: String { isBand ? String(localized: "Band") : String(localized: "Team") }
    /// "this Sunday" or "this gig", for a sentence about the date that the setlist is for.
    var thisDate: String { isBand ? String(localized: "this gig") : String(localized: "this Sunday") }
    /// "church" or "band", for a sentence about the whole group.
    var noun: String { isBand ? String(localized: "band") : String(localized: "church") }
    var nounTitle: String { isBand ? String(localized: "Band") : String(localized: "Church") }
    /// What the people in the group are called in a sentence: "your team" or "your band".
    var group: String { isBand ? String(localized: "band") : String(localized: "team") }
    /// The badge on a song played in a key other than the group's.
    var notGroupKey: String { isBand ? String(localized: "Not the band's key") : String(localized: "Not the team key") }
    /// A post is a note in a band; an announcement is an announcement in both.
    func title(of post: PostKind) -> String { post == .post && isBand ? String(localized: "Note") : post.title }
    var postPrompt: String { isBand ? String(localized: "Share a note with your band") : String(localized: "Share with your team") }
    var emptyFeed: String {
        isBand ? String(localized: "Nothing in the feed yet. Share a note with the band, or a leader can pin an announcement.")
               : String(localized: "Nothing in the feed yet. Share a devotion, a prayer request or anything else with the team.")
    }
    /// The verse at the foot of a church group's Team feed (design: type-scripture). Faith words stay inside church groups, so a band has none (VISION.md).
    var feedVerse: String? { isBand ? nil : String(localized: "\u{201C}Sing to him a new song; play skillfully, and shout for joy.\u{201D} Psalm 33:3") }
    /// The button and menu items for editing and removing a date.
    func removeThis(_ kind: DateKind) -> String { isBand ? (kind == .rehearsal ? String(localized: "Remove this rehearsal") : String(localized: "Remove this gig")) : String(localized: "Remove this service") }
    func removeMenuItem(_ kind: DateKind) -> String { isBand ? (kind == .rehearsal ? String(localized: "Remove rehearsal") : String(localized: "Remove gig")) : String(localized: "Remove service") }
    var editMenuItem: String { isBand ? String(localized: "Edit parts") : String(localized: "Edit who plays") }
    /// The Library chip that holds the group's songs.
    var libraryChip: String { isBand ? String(localized: "Band") : String(localized: "Church") }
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
        if store.hasSeveralGroups { return switch self { case .sunday: String(localized: "Lineup"); case .team: String(localized: "Groups"); default: title } }
        return title(store.words, justMe: store.isJustMe)
    }
}
