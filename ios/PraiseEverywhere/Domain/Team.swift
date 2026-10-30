import Foundation

/// What first run decides about this person. Until the backend exists, Create a church makes you Anna (the leader) and
/// joining with any 6-character code makes you Daniel (a member) (PRE-9 assumptions); the store keeps the name.
enum Identity {
    case leader, member
    var name: String { self == .leader ? "Anna Visser" : "Daniel Bakker" }
}

enum PostKind: String, Codable, CaseIterable, Identifiable {
    case prayer, devotion, announcement
    var id: String { rawValue }
    var title: String { switch self { case .prayer: "Prayer"; case .devotion: "Devotion"; case .announcement: "Announcement" } }
    var placeholder: String { self == .prayer ? "What can the team pray for?" : "Share with your team" }
}

/// A post in the team feed (PRD 6.1 G): announcements by the leader, devotions and prayer requests by anyone.
struct Post: Identifiable, Codable, Hashable {
    static let expiryDays = 30

    var id: String
    var kind: PostKind
    var author: String
    var body: String
    /// Scripture or a quote on a devotion, set in italic Newsreader.
    var verse: String?
    var createdAt: Date
    /// A prayer request expires 30 days after it was posted unless its author keeps it.
    var keep = false
    /// Teammates praying, before this person's own tap.
    var praying = 0
    /// Announcements are pinned to the top of the feed.
    var pinned = false

    var expiresAt: Date? {
        guard kind == .prayer, !keep else { return nil }
        return Calendar.current.date(byAdding: .day, value: Self.expiryDays, to: createdAt)
    }

    func isExpired(at now: Date) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= now
    }

    /// "Now", "12m", "3h", "Yesterday", "Mon" or "26 Oct", as the design's cards show it.
    func timeLabel(now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(createdAt)
        if seconds < 60 { return "Now" }
        if seconds < 3_600 { return "\(Int(seconds / 60))m" }
        if seconds < 24 * 3_600 { return "\(Int(seconds / 3_600))h" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(createdAt, inSameDayAs: yesterday) { return "Yesterday" }
        if seconds < 7 * 24 * 3_600 { return createdAt.formatted(.dateTime.weekday(.abbreviated)) }
        return createdAt.formatted(.dateTime.day().month(.abbreviated))
    }

    /// "Expires 26 Nov" on a prayer request, "Kept" once its author keeps it.
    var expiryLabel: String? {
        guard kind == .prayer else { return nil }
        guard let expiresAt else { return "Kept" }
        return "Expires \(expiresAt.formatted(.dateTime.day().month(.abbreviated)))"
    }
}

/// The team's feed as kept on this device: the posts and what this person did with them.
struct TeamState: Codable, Hashable {
    var posts: [Post] = []
    /// Posts this person tapped Pray on.
    var prayed: Set<String> = []
    /// Posts this person reported: hidden from them at once, listed for the leader (PRD 6.1 G).
    var reported: Set<String> = []
    /// Posts the leader removed.
    var removed: Set<String> = []
    /// Teammates this person blocked, by name.
    var blocked: Set<String> = []
}

/// The Sunday band's sample feed and invite code (PRD 7.5, design TeamScreen); the band itself is `SampleChurch.people`.
enum SampleTeam {
    static let inviteCode = "RVS-4K2"

    static func role(of name: String) -> String? { SampleChurch.people.first { $0.name == name }?.role }

    /// The three posts the design shows, dated from `now` so they read "1h", "3h" and "Yesterday".
    static func posts(now: Date) -> [Post] {
        [
            Post(id: "sample-announcement", kind: .announcement, author: "Anna Visser",
                 body: "Run-through at 9:15 on Sunday. Ruth, the click is on in-ears this week.", createdAt: now.addingTimeInterval(-3_600), pinned: true),
            Post(id: "sample-prayer", kind: .prayer, author: "Esther de Vries",
                 body: "Please pray for my mum's surgery on Thursday.", createdAt: now.addingTimeInterval(-3 * 3_600), praying: 5),
            Post(id: "sample-devotion", kind: .devotion, author: "Daniel Bakker",
                 body: "A thought for this week as we learn Be Thou My Vision together.",
                 verse: "“Behold, I am making all things new.” Revelation 21:5", createdAt: now.addingTimeInterval(-26 * 3_600)),
        ]
    }
}

/// The 6-character invite code (PRD 7.3 screen 4), typed as "rvs4k2" and shown as "RVS-4K2".
enum InviteCode {
    static let length = 6

    /// Keeps letters and digits, uppercased, at most six, with the design's hyphen after the third.
    static func format(_ raw: String) -> String {
        let chars = raw.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(length)
        guard chars.count > 3 else { return String(chars) }
        return String(chars.prefix(3)) + "-" + String(chars.dropFirst(3))
    }

    static func isComplete(_ code: String) -> Bool {
        code.filter { $0.isLetter || $0.isNumber }.count == length
    }

    /// The field's text after an edit, in the design's shape, and where its caret goes: after the same characters it followed.
    static func edit(_ text: String, replacing ranges: [NSRange], with typed: String) -> (text: String, caret: Int) {
        let ordered = ranges.sorted { $0.location < $1.location }
        var edited = text as NSString
        for range in ordered.dropFirst().reversed() { edited = edited.replacingCharacters(in: range, with: "") as NSString }
        let first = ordered.first ?? NSRange(location: edited.length, length: 0)
        let caret = edited.substring(to: first.location) + typed
        return (format(edited.replacingCharacters(in: first, with: typed)), format(caret).utf16.count)
    }
}
