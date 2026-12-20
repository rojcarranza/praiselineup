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
        isBand
            ? String(localized: "Nothing in the feed yet. Share a note with the band, or a leader can pin an announcement.")
            : String(localized: "Nothing in the feed yet. Share a devotion, a prayer request or anything else with the team.")
    }
    /// The verse at the foot of a church group's Team feed (design: type-scripture, and faith language only inside a church group).
    var feedVerse: String? { isBand ? nil : String(localized: "\u{201C}Sing to him a new song; play skillfully, and shout for joy.\u{201D} Psalm 33:3") }
    /// The button and menu items for editing and removing a date.
    func removeThis(_ kind: DateKind) -> String {
        isBand
            ? (kind == .rehearsal ? String(localized: "Remove this rehearsal") : String(localized: "Remove this gig"))
            : String(localized: "Remove this service")
    }
    func removeMenuItem(_ kind: DateKind) -> String {
        isBand ? (kind == .rehearsal ? String(localized: "Remove rehearsal") : String(localized: "Remove gig")) : String(localized: "Remove service")
    }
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
        return switch self {
        case .sunday: words.homeTab
        case .team: words.groupTab
        default: title
        }
    }
}

extension AppSection {
    /// The tab's name for this person right now: Practice and Groups for Just me, the group's words for one group, Lineup and Groups for two or more.
    @MainActor func title(_ store: ChurchStore) -> String {
        if store.hasSeveralGroups {
            return switch self {
            case .sunday: String(localized: "Lineup")
            case .team: String(localized: "Groups")
            default: title
            }
        }
        return title(store.words, justMe: store.isJustMe)
    }
}

/// A church's name for tight places, without the word for church: "New Life Church" reads "New Life".
enum ShortName {
    /// The word for church at the end of a name, in languages that put it last as a word of its own.
    static let trailing: Set<String> = ["church"]
    /// The word for church at the start of a name, in languages that put it first.
    static let leading: Set<String> = ["iglesia", "igreja", "église", "eglise", "chiesa", "gereja"]
    /// Small words a name never starts its short form with: "Iglesia de Dios" stays whole.
    static let linking = Set<String>([
        "of", "the", "on", "at", "in", "for", "a", "an", "de", "del", "la", "las", "los", "el", "da", "do", "dos", "das", "di", "du", "des", "d'", "van", "der",
        "den", "het", "y", "e",
    ])
    /// Words that cannot stand alone as a church's name: "Christ Church", "Baptist Church", "Iglesia Evangélica" stay whole.
    static let notAlone = Set<String>([
        "christ", "holy", "new", "old", "first", "free", "our", "community", "bible", "baptist", "methodist", "catholic",
        "evangelical", "reformed", "lutheran", "pentecostal", "anglican", "presbyterian", "united", "parish",
        "bautista", "evangélica", "evangelica", "católica", "catolica", "cristiana", "pentecostal", "evangélique", "évangélique",
        "batista", "cristã", "cattolica", "kristen", "protestante", "protestant", "evangelico", "evangélico", "cristiano", "cristão", "unida", "unie",
        "adventista", "metodista", "presbiteriana", "luterana", "anglicana", "reformada", "apostólica", "apostolica",
    ])

    static func of(_ name: String, kind: GroupKind) -> String {
        guard kind == .church else { return name }
        let words = name.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count >= 2 else { return name }
        var rest: [String]
        if let last = words.last, trailing.contains(last.lowercased()) {
            rest = Array(words.dropLast())
            // "Christ Church" and "Baptist Church" stay whole: one word that cannot stand alone.
            if rest.count == 1, notAlone.contains(rest[0].lowercased()) { return name }
        } else if let first = words.first, leading.contains(first.lowercased()) {
            rest = Array(words.dropFirst())
            // In these languages the adjective follows: "Iglesia Bautista Central" stays whole; "Iglesia Nueva Vida" reads "Nueva Vida".
            if notAlone.contains(rest[0].lowercased()) { return name }
        } else {
            return name
        }
        guard let head = rest.first, !linking.contains(head.lowercased()) else { return name }
        return rest.joined(separator: " ")
    }
}

extension ShortName {
    /// The name for chips and tags: the short form, unless another of this person's groups would show the same words.
    static func tag(of church: ChurchDTO, among all: [ChurchDTO]) -> String {
        let short = of(church.name, kind: church.kind)
        let clash = all.contains { $0.id != church.id && ($0.name == short || of($0.name, kind: $0.kind) == short) }
        return clash ? church.name : short
    }
}

extension ChurchStore {
    /// Each group's name for chips and tags: "New Life" for "New Life Church". VoiceOver and every other place keep the full name.
    func tagName(of id: UUID) -> String {
        guard let group = groups.first(where: { $0.id == id }) else { return "" }
        return ShortName.tag(of: group.church, among: groups.map(\.church))
    }
}
