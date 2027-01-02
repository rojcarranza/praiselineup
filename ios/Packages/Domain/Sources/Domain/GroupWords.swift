import Foundation

/// The words that follow a group's kind (PRD 7.7): a church team reads This Sunday and posts; a band reads Next gig and notes.
/// A band never reads CCLI, SongSelect, devotion or prayer.
public struct GroupWords: Equatable, Sendable {
    public var kind: GroupKind

    public var isBand: Bool { kind == .band }

    /// The title of the page under Home, whose tab has one name for everyone.
    public var homeTitle: String { isBand ? String(localized: "Next gig") : String(localized: "This Sunday") }
    /// "this Sunday" or "this gig", for a sentence about the date that the setlist is for.
    public var thisDate: String { isBand ? String(localized: "this gig") : String(localized: "this Sunday") }
    /// "church" or "band", for a sentence about the whole group.
    public var noun: String { isBand ? String(localized: "band") : String(localized: "church") }
    public var nounTitle: String { isBand ? String(localized: "Band") : String(localized: "Church") }
    /// What the people in the group are called in a sentence: "your team" or "your band".
    public var group: String { isBand ? String(localized: "band") : String(localized: "team") }
    /// Why a post or a new date is refused when the server has no team for the group.
    public var noTeam: String {
        isBand ? String(localized: "This band is not set up for posts and dates yet.") : String(localized: "This church has no team yet.")
    }
    /// The badge on a song played in a key other than the group's.
    public var notGroupKey: String { isBand ? String(localized: "Not the band's key") : String(localized: "Not the team key") }
    /// A post is a note in a band; an announcement is an announcement in both.
    public func title(of post: PostKind) -> String { post == .post && isBand ? String(localized: "Note") : post.title }
    public var postPrompt: String { isBand ? String(localized: "Share a note with your band") : String(localized: "Share with your team") }
    public var emptyFeed: String {
        isBand
            ? String(localized: "Nothing in the feed yet. Share a note with the band, or a leader can pin an announcement.")
            : String(localized: "Nothing in the feed yet. Share a devotion, a prayer request or anything else with the team.")
    }
    /// The verse at the foot of a church group's Team feed (design: type-scripture, and faith language only inside a church group).
    public var feedVerse: String? { isBand ? nil : String(localized: "\u{201C}Sing to him a new song; play skillfully, and shout for joy.\u{201D} Psalm 33:3") }
    /// The button and menu items for editing and removing a date.
    public func removeThis(_ kind: DateKind) -> String {
        isBand
            ? (kind == .rehearsal ? String(localized: "Remove this rehearsal") : String(localized: "Remove this gig"))
            : String(localized: "Remove this service")
    }
    public func removeMenuItem(_ kind: DateKind) -> String {
        isBand ? (kind == .rehearsal ? String(localized: "Remove rehearsal") : String(localized: "Remove gig")) : String(localized: "Remove service")
    }
    public var editMenuItem: String { isBand ? String(localized: "Edit parts") : String(localized: "Edit who plays") }
    /// What a date's card says to a person who has no part in it.
    public var noPart: String { isBand ? String(localized: "Not playing this time") : String(localized: "Not serving this time") }
    /// A person's parts on a date and when it starts: "Drums, gig 20:30."
    public func parts(_ parts: String, on kind: DateKind, at time: String) -> String {
        guard isBand else { return String(localized: "\(parts), service \(time).") }
        return kind == .rehearsal ? String(localized: "\(parts), rehearsal \(time).") : String(localized: "\(parts), gig \(time).")
    }
    /// The Settings switch that writes the dates a person plays on to their calendar.
    public var calendarSwitch: String { isBand ? String(localized: "Add my gigs to Calendar") : String(localized: "Add my services to Calendar") }
    /// The Schedule's Away dates row before any day is marked, and the line at the top of its sheet.
    public var awayPrompt: String { isBand ? String(localized: "Mark the days you can't play") : String(localized: "Mark the days you can't serve") }
    public var awayReason: String {
        isBand
            ? String(localized: "Your leaders see these days when they fill the parts, in every group you're in. No one else sees them.")
            : String(localized: "Your leaders see these days when they fill the rota, in every group you're in. No one else sees them.")
    }
    /// The Library chip that holds the group's songs.
    public var libraryChip: String { isBand ? String(localized: "Band") : String(localized: "Church") }

    public init(kind: GroupKind) {
        self.kind = kind
    }
}

/// A church's name for tight places, without the word for church: "New Life Church" reads "New Life".
public enum ShortName: Sendable {
    /// The word for church at the end of a name, in languages that put it last as a word of its own.
    public static let trailing: Set<String> = ["church"]
    /// The word for church at the start of a name, in languages that put it first.
    public static let leading: Set<String> = ["iglesia", "igreja", "église", "eglise", "chiesa", "gereja"]
    /// Small words a name never starts its short form with: "Iglesia de Dios" stays whole.
    public static let linking = Set<String>([
        "of", "the", "on", "at", "in", "for", "a", "an", "de", "del", "la", "las", "los", "el", "da", "do", "dos", "das", "di", "du", "des", "d'", "van", "der",
        "den", "het", "y", "e",
    ])
    /// Words that cannot stand alone as a church's name: "Christ Church", "Baptist Church", "Iglesia Evangélica" stay whole.
    public static let notAlone = Set<String>([
        "christ", "holy", "new", "old", "first", "free", "our", "community", "bible", "baptist", "methodist", "catholic",
        "evangelical", "reformed", "lutheran", "pentecostal", "anglican", "presbyterian", "united", "parish",
        "bautista", "evangélica", "evangelica", "católica", "catolica", "cristiana", "pentecostal", "evangélique", "évangélique",
        "batista", "cristã", "cattolica", "kristen", "protestante", "protestant", "evangelico", "evangélico", "cristiano", "cristão", "unida", "unie",
        "adventista", "metodista", "presbiteriana", "luterana", "anglicana", "reformada", "apostólica", "apostolica",
    ])

    public static func of(_ name: String, kind: GroupKind) -> String {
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
