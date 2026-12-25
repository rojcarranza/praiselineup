import Foundation

/// What first run decides about this person. Until the backend exists, Create a church makes you Anna (the leader) and
/// joining with any 6-character code makes you Daniel (a member) (PRE-9 assumptions); the store keeps the name.
public enum Identity: Sendable {
    case leader, member
    public var name: String { self == .leader ? "Anna Visser" : "Daniel Bakker" }
}

/// PLS-7, the captain's words: "Post can be devotion or prayer or anything and announcement."
public enum PostKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case post, announcement
    /// A member's "Request a song" (PRD 6.3, Q15). On the server it is a post; see `SongRequestWire`.
    case songRequest
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .post: String(localized: "Post")
        case .announcement: String(localized: "Announcement")
        case .songRequest: String(localized: "Song request")
        }
    }

    /// Anything but an announcement or a song request is a post, a devotion or prayer request saved by an earlier version included.
    public init(named name: String) { self = PostKind(rawValue: name) ?? .post }

    public init(from decoder: Decoder) throws { self.init(named: try decoder.singleValueContainer().decode(String.self)) }
}

/// A song request travels as an ordinary post (the server takes `post` and `announcement` only) whose words start with a fixed marker, so
/// the server and an app from before song requests show it as a post and an app with them shows a song request.
public enum SongRequestWire: Sendable {
    public static let marker = "[song request] "

    /// What goes to the server: the kind and the words, the request's marker added.
    public static func outgoing(_ kind: PostKind, body: String) -> (kind: String, body: String) {
        kind == .songRequest ? (PostKind.post.rawValue, marker + body) : (kind.rawValue, body)
    }

    /// What the server sent, as the app keeps it: a post whose words start with the marker is a song request.
    public static func incoming(kind: String, body: String) -> (kind: PostKind, body: String) {
        let k = PostKind(named: kind)
        guard k == .post, body.hasPrefix(marker) else { return (k, body) }
        return (.songRequest, String(body.dropFirst(marker.count)))
    }
}

/// A post's way to the team (docs/state-machines/build-plan.md, change 32). One value on each post, moved only by `after(_:)`:
/// `queued` (made here, waiting to be sent), `sending` (on its way, or stopped without an answer: the server may have it, so a delete is sent after it), `sent` (the server has it and gave it its own id), `refused` (the
/// server turned it down for good: it stays on its author's feed, marked, with Try again and Delete) and `withdrawn` (deleted before it
/// went: the store drops the post and its waiting send, so teammates never hear of it).
public enum PostDelivery: Codable, Hashable, Sendable {
    case queued, sending, sent
    case refused(String)
    case withdrawn

    public enum Event: Equatable, Sendable {
        /// The send of the post starts.
        case sendStarted
        /// The server has the post.
        case accepted
        /// The server refused the post for good, with its words.
        case refused(String)
        /// The author deleted it.
        case deleted
        /// The author taps Try again on a refused post.
        case retried
    }

    /// The server's words when the post was refused.
    public var refusal: String? { if case .refused(let why) = self { why } else { nil } }

    public func after(_ event: Event) -> PostDelivery {
        switch (self, event) {
        case (.withdrawn, _): return .withdrawn
        case (.queued, .deleted), (.refused, .deleted): return .withdrawn
        case (.queued, .sendStarted): return .sending
        case (.sending, .accepted): return .sent
        case (.sending, .refused(let why)): return .refused(why)
        case (.refused, .retried): return .queued
        default: return self
        }
    }
}

/// A post in the team feed (PRD 6.1 G): announcements by the leader, posts by anyone. Nothing expires.
public struct Post: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var kind: PostKind
    /// The author's name as the server last sent it, shown when the member list does not hold them.
    public var author: String
    /// Who wrote it (PLS-587): a member's account; nil on the sample feed and on a post saved before, whose author is their name.
    public var authorKey: PersonKey?
    public var body: String
    /// Scripture or a quote on a devotion posted before posts became generic, set in italic Newsreader.
    public var verse: String?
    public var createdAt: Date
    /// Announcements are pinned to the top of the feed.
    public var pinned = false
    /// How the post is getting to the team. Missing in a feed saved before this existed: `delivery` reads a server id as sent and a local
    /// id as queued. Moved only by `move(_:)`.
    public private(set) var delivery: PostDelivery?

    public var deliveryState: PostDelivery { delivery ?? (UUID(uuidString: id) != nil ? .sent : .queued) }
    public mutating func move(_ event: PostDelivery.Event) { delivery = deliveryState.after(event) }

    /// Who wrote it, to tell whether it is mine and whom to block.
    public var by: PersonKey { authorKey ?? .name(author) }

    /// "Now", "12m", "3h", "Yesterday", "Mon" or "26 Oct", as the design's cards show it.
    public func timeLabel(now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(createdAt)
        if seconds < 60 { return String(localized: "Now") }
        if seconds < 3_600 { return String(localized: "\(Int(seconds / 60))m") }
        if seconds < 24 * 3_600 { return String(localized: "\(Int(seconds / 3_600))h") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(createdAt, inSameDayAs: yesterday) {
            return String(localized: "Yesterday")
        }
        if seconds < 7 * 24 * 3_600 { return createdAt.formatted(.dateTime.weekday(.abbreviated)) }
        return createdAt.formatted(.dateTime.day().month(.abbreviated))
    }

    public init(
        id: String, kind: PostKind, author: String, authorKey: PersonKey? = nil, body: String, verse: String? = nil, createdAt: Date, pinned: Bool = false,
        delivery: PostDelivery? = nil
    ) {
        self.id = id
        self.kind = kind
        self.author = author
        self.authorKey = authorKey
        self.body = body
        self.verse = verse
        self.createdAt = createdAt
        self.pinned = pinned
        self.delivery = delivery
    }
}

/// The team's feed as kept on this device: the posts and what this person did with them.
public struct TeamState: Codable, Hashable, Sendable {
    public var posts: [Post] = []
    /// Posts this person reported: hidden from them at once, listed for the leader (PRD 6.1 G).
    public var reported: Set<String> = []
    /// Posts the leader removed.
    public var removed: Set<String> = []
    /// Teammates this person blocked: members by account (PLS-587), the sample band by name.
    public var blocked: Set<PersonKey> = []
    /// Announcements this person closed on This Sunday, by post id: a new announcement with the same words still shows, and one closed
    /// stays closed after a newer one is removed. `renamePost` carries an id like it carries `reported` and `removed`.
    public var closedAnnouncements: Set<String> = []

    public init(posts: [Post] = [], reported: Set<String> = [], removed: Set<String> = [], blocked: Set<PersonKey> = [], closedAnnouncements: Set<String> = [])
    {
        self.posts = posts
        self.reported = reported
        self.removed = removed
        self.blocked = blocked
        self.closedAnnouncements = closedAnnouncements
    }
}

extension TeamState {
    /// A feed saved before announcements were closed by id has no such set: it reads as empty.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        posts = try c.decode([Post].self, forKey: .posts)
        reported = try c.decode(Set<String>.self, forKey: .reported)
        removed = try c.decode(Set<String>.self, forKey: .removed)
        blocked = try c.decode(Set<PersonKey>.self, forKey: .blocked)
        closedAnnouncements = try c.decodeIfPresent(Set<String>.self, forKey: .closedAnnouncements) ?? []
    }
}

/// The Sunday band's sample feed and invite code (PRD 7.5, design TeamScreen); the band itself is `SampleGroup.people`.
public enum SampleTeam: Sendable {
    public static let inviteCode = "RVS-4K2"

    public static func role(of name: String) -> String? { SampleGroup.people.first { $0.name == name }.map(\.role) }

    /// The three posts the design shows, dated from `now` so they read "1h", "3h" and "Yesterday" at any hour of an ordinary day: the
    /// devotion is posted at the start of the day before, so it is a whole day old and on yesterday's date even just after midnight. In
    /// the first hour after a spring-forward night it reads "23h" instead, because that yesterday was only 23 hours long and
    /// `Post.timeLabel` shows hours under 24.
    public static func posts(now: Date, calendar: Calendar = .current) -> [Post] {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(-26 * 3_600)
        return [
            Post(
                id: "sample-announcement", kind: .announcement, author: "Anna Visser",
                body: String(localized: "Run-through at 9:15 on Sunday. Ruth, the click is on in-ears this week."), createdAt: now.addingTimeInterval(-3_600),
                pinned: true),
            Post(
                id: "sample-prayer", kind: .post, author: "Esther de Vries",
                body: String(localized: "Please pray for my mum's surgery on Thursday."), createdAt: now.addingTimeInterval(-3 * 3_600)),
            Post(
                id: "sample-devotion", kind: .post, author: "Daniel Bakker",
                body: String(localized: "A thought for this week as we learn Be Thou My Vision together."),
                verse: String(localized: "“Behold, I am making all things new.” Revelation 21:5"), createdAt: yesterday),
        ]
    }
}

/// The 6-character invite code (PRD 7.3 screen 4), typed as "rvs4k2" and shown as "RVS-4K2".
public enum InviteCode: Sendable {
    public static let length = 6

    /// Keeps letters and digits, uppercased, at most six, with the design's hyphen after the third.
    public static func format(_ raw: String) -> String {
        let chars = raw.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(length)
        guard chars.count > 3 else { return String(chars) }
        return String(chars.prefix(3)) + "-" + String(chars.dropFirst(3))
    }

    public static func isComplete(_ code: String) -> Bool {
        code.filter { $0.isLetter || $0.isNumber }.count == length
    }

    /// The field's text after an edit, in the design's shape, and where its caret goes: after the same characters it followed.
    public static func edit(_ text: String, replacing ranges: [NSRange], with typed: String) -> (text: String, caret: Int) {
        let ordered = ranges.sorted { $0.location < $1.location }
        var edited = text as NSString
        for range in ordered.dropFirst().reversed() { edited = edited.replacingCharacters(in: range, with: "") as NSString }
        let first = ordered.first ?? NSRange(location: edited.length, length: 0)
        let caret = edited.substring(to: first.location) + typed
        return (format(edited.replacingCharacters(in: first, with: typed)), format(caret).utf16.count)
    }
}
