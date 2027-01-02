import Foundation

/// What the This Sunday widget shows. The app writes it into the app group's shared folder each time This Sunday changes,
/// and the widget only reads it, so the widget needs no sign-in, no network and no copy of the store.
/// The widget formats the date itself, so it follows the phone's language.
struct NextDateSnapshot: Codable, Equatable {
    struct Song: Codable, Equatable {
        var title: String
        var key: String
    }

    /// The group's name, or the setlist's name for a Just me player.
    var groupName: String
    /// A Just me player has a setlist to practise and no date.
    var isPractice: Bool
    var date: Date?
    var place: String
    var songs: [Song]
    /// Nil in a file an older version wrote, which reads as a church's.
    var isBand: Bool?

    /// What the widget calls the date or the setlist, in the group's words.
    var heading: String {
        if isPractice { return String(localized: "Practice") }
        return isBand == true ? String(localized: "Next gig") : String(localized: "This Sunday")
    }

    static let groupID = "group.com.rojcarranza.praiselineup"
    static let fileName = "this-sunday.json"
    /// The link that opens stage mode: a tapped widget, and the same address a Shortcut or a bookmark can open.
    static let stageURL = URL(string: "praiselineup://stage")!

    /// The shared folder, or nil on a build that is not signed with the app group.
    static func sharedFolder() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    func write(in folder: URL? = NextDateSnapshot.sharedFolder()) throws {
        guard let folder else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(self).write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
    }

    static func read(in folder: URL? = NextDateSnapshot.sharedFolder()) -> NextDateSnapshot? {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(NextDateSnapshot.self, from: data)
    }

    /// The widget's headline kind of day: nothing planned yet, a date still ahead, or one already past (until the app next runs).
    func isPast(now: Date = .now) -> Bool {
        guard let date else { return false }
        return date.addingTimeInterval(4 * 3600) < now
    }
}
