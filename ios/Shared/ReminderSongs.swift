import Foundation

/// The titles of the songs this phone knows, by the server's song id, for the day-before reminder (PLS-331). The server's push says
/// "2 songs not marked Ready yet" and carries only the songs' ids, so no title goes through Apple's push service. The app writes this
/// file into the app group's shared folder whenever its songs change, and the notification extension reads it to name the songs.
struct ReminderSongs: Codable, Equatable {
    /// Song title by the server's song id, spelled as `UUID.uuidString` spells it.
    var titles: [String: String]

    static let fileName = "reminder-songs.json"

    func write(in folder: URL? = ThisSundaySnapshot.sharedFolder()) throws {
        guard let folder else { return }
        try JSONEncoder().encode(self).write(
            to: folder.appendingPathComponent(Self.fileName), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func read(in folder: URL? = ThisSundaySnapshot.sharedFolder()) -> ReminderSongs? {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(ReminderSongs.self, from: data)
    }

    /// The id as this file keeps it: a server id in `UUID.uuidString`'s spelling, whatever case the push spells it in.
    static func key(_ id: String) -> String { UUID(uuidString: id)?.uuidString ?? id }

    /// The reminder's words with its songs named, in the push's order: "Not marked Ready: Amazing Grace and How Great Thou Art".
    /// A song this phone has no title for is counted at the end ("and 1 more"). Nil for any other push, or when the phone knows none
    /// of the songs, so the server's own words stay. In English, as the server writes the title above it and every other push.
    func body(userInfo: [AnyHashable: Any]) -> String? {
        guard userInfo["kind"] as? String == "reminder", let ids = userInfo["songIDs"] as? [String], !ids.isEmpty else { return nil }
        let known = ids.compactMap { titles[Self.key($0)] }
        guard !known.isEmpty else { return nil }
        let unknown = ids.count - known.count
        let names = known + (unknown > 0 ? ["\(unknown) more"] : [])
        return "Not marked Ready: " + names.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }
}
