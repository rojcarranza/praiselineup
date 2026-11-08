import Foundation

/// What the This Sunday widget shows. The app writes it into the app group's shared folder each time This Sunday changes,
/// and the widget only reads it, so the widget needs no sign-in, no network and no copy of the store.
/// The widget formats the date itself, so it follows the phone's language.
struct ThisSundaySnapshot: Codable, Equatable {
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

    static let groupID = "group.com.rojcarranza.praiseeverywhere"
    static let fileName = "this-sunday.json"
    /// The link that opens stage mode: a tapped widget, and the same address a Shortcut or a bookmark can open.
    static let stageURL = URL(string: "playskillfully://stage")!

    /// The shared folder, or nil on a build that is not signed with the app group.
    static func sharedFolder() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    func write(in folder: URL? = ThisSundaySnapshot.sharedFolder()) throws {
        guard let folder else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(self).write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
    }

    static func read(in folder: URL? = ThisSundaySnapshot.sharedFolder()) -> ThisSundaySnapshot? {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ThisSundaySnapshot.self, from: data)
    }

    /// The widget's headline kind of day: nothing planned yet, a date still ahead, or one already past (until the app next runs).
    func isPast(now: Date = .now) -> Bool {
        guard let date else { return false }
        return date.addingTimeInterval(4 * 3600) < now
    }
}
