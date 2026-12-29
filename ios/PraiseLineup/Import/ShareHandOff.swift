import Domain
import Foundation
import os

// The hand-over between the share panel and the app (PLS-649). Both sit in the app group, so they share a folder and nothing else:
// the app writes what the panel offers (`AddToSnapshot`), the panel writes the song the person saved (`SharedSongFile`), and the app picks
// the file up and adds the song the next time it opens or comes to the front.

/// Where a shared song goes: the person's own songs, or a group they lead.
enum ShareTarget: Codable, Hashable {
    case mine
    case group(UUID)
}

/// What the panel offers in Add to. The app writes it each time its groups, their looks, the library's name or its songs change, as
/// `NextDateSnapshot` does for the widget; the panel only reads it, so it needs no sign-in, no network and no copy of the store.
struct AddToSnapshot: Codable, Equatable {
    struct Group: Codable, Hashable, Identifiable {
        var id: UUID
        var name: String
        var isBand: Bool
        /// The group's own icon and colour for this person, by key (`GroupIcon`, `LookColor`).
        var icon: String
        var color: String
    }

    /// The name this person gave their own songs, such as Mine.
    var libraryName: String
    /// The icon and colour this person gave their own songs, by key; nil while they wear the original one.
    var libraryLook: LibraryLookKeys?
    /// The groups this person leads: only a leader adds to a group's songs.
    var groups: [Group]
    /// Whether Add to shows at all: a person in one group, or none, has one library.
    var asksWhere: Bool
    /// The songs each library already holds, by id and CCLI number, which the import review counts as the same song. A group's list is its own
    /// songs, so the panel answers for the library picked, not for the one open in the app.
    var held: [Held]

    struct Held: Codable, Equatable {
        var target: ShareTarget
        var ids: [String]
        var ccli: [String]
    }

    /// The libraries that already hold this song.
    func libraries(holding song: Song) -> Set<ShareTarget> {
        Set(held.filter { SongImport.isHeld(song, ids: Set($0.ids), ccli: Set($0.ccli)) }.map(\.target))
    }

    static let fileName = "add-to.json"

    func targets() -> [ShareTarget] { [.mine] + groups.map { .group($0.id) } }

    /// A last pick that is no longer on offer falls back to the person's own songs. With no list to pick from, a leader's song is for their
    /// one group, named here because the person may leave it before the app adds the song.
    func valid(_ pick: ShareTarget?) -> ShareTarget {
        guard asksWhere else { return groups.first.map { .group($0.id) } ?? .mine }
        return pick.flatMap { targets().contains($0) ? $0 : nil } ?? .mine
    }

    func write(in folder: URL? = ShareHandOff.folder()) throws {
        guard let folder else { return }
        try JSONEncoder().encode(self).write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
    }

    static func read(in folder: URL? = ShareHandOff.folder()) -> AddToSnapshot? {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(AddToSnapshot.self, from: data)
    }
}

/// A song the person saved in the share panel, waiting for the app to add it.
struct SharedSongFile: Codable, Equatable {
    var song: Song
    var target: ShareTarget
    var savedAt: Date
}

enum ShareHandOff {
    static let groupID = "group.com.rojcarranza.praiselineup"
    static let songsFolder = "shared-songs"
    static let lastPickKey = "share-last-pick"

    /// The shared folder, or nil on a build that is not signed with the app group.
    static func folder() -> URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) }

    static func write(_ file: SharedSongFile, in folder: URL? = folder()) throws {
        guard let folder else { return }
        let directory = folder.appendingPathComponent(songsFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(file).write(to: directory.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
    }

    /// The songs waiting, oldest first, each with the file to delete once it is added. A file that cannot be read is deleted: nothing could add it.
    static func pending(in folder: URL? = folder()) -> [(url: URL, file: SharedSongFile)] {
        guard let folder else { return [] }
        let directory = folder.appendingPathComponent(songsFolder, isDirectory: true)
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let found = urls.filter { $0.pathExtension == "json" }.compactMap { url -> (URL, SharedSongFile)? in
            guard let data = try? Data(contentsOf: url), let file = try? decoder.decode(SharedSongFile.self, from: data) else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return (url, file)
        }
        return found.sorted { $0.1.savedAt < $1.1.savedAt }.map { (url: $0.0, file: $0.1) }
    }

    /// The app group's own settings, which the panel and the app both read; nil on a build that is not signed with the app group.
    static func groupDefaults() -> UserDefaults? { UserDefaults(suiteName: groupID) }

    /// The last Add to pick, kept where the panel wrote it.
    static func lastPick(in defaults: UserDefaults? = groupDefaults()) -> ShareTarget? {
        guard let data = defaults?.data(forKey: lastPickKey) else { return nil }
        return try? JSONDecoder().decode(ShareTarget.self, from: data)
    }

    static func remember(_ pick: ShareTarget, in defaults: UserDefaults? = groupDefaults()) {
        do { defaults?.set(try JSONEncoder().encode(pick), forKey: lastPickKey) } catch {
            // The share panel compiles this file without `PLLog`, so the logger is made here.
            Logger(subsystem: "com.rojcarranza.praiselineup", category: "share").error(
                "The last share pick could not be saved: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    /// This device is erased (`DeviceErase`): the panel offers the person's own songs first again, as on a new install.
    static func forgetLastPick(in defaults: UserDefaults? = groupDefaults()) { defaults?.removeObject(forKey: lastPickKey) }
}
